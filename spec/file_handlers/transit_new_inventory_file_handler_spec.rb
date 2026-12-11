require 'rails_helper'

# TTPLAT-3132: the handler's fallback branch for files without a template
# definer was deleted. It held the handler's only Asset references, and it
# could not run: a file with none of the 11 template sheets has no definer, and
# the handler calls @template_definer.asset_tag_column_number on the first data
# row, which raises before the branch is reached.
#
# Nothing here reads a real spreadsheet. SpreadsheetReader is stubbed to serve
# one header row and one data row. User.find(1) is stubbed because the handler
# loads the system user by that id.
#
# Hiding Asset: hide_const alone is not enough in the dummy app. The classic
# autoloader still finds app/models/asset.rb and raises LoadError. Blocking the
# file lookup as well gives the NameError that production raises once asset.rb
# is gone.
RSpec.describe TransitNewInventoryFileHandler do

  let!(:organization) { create(:organization) }
  let!(:user)         { create(:normal_user, organization: organization) }
  let(:handler)       { described_class.new(upload) }
  let(:reader)        { double('reader') }

  def hide_legacy_asset
    hide_const('Asset')
    allow(ActiveSupport::Dependencies).to receive(:search_for_file).and_wrap_original do |m, path_suffix|
      path_suffix == 'asset' ? nil : m.call(path_suffix)
    end
  end

  # Row 2 is the column header row; row 3 is the only data row.
  def serve(sheets, columns, cells)
    allow(SpreadsheetReader).to receive(:new).and_return(reader)
    allow(reader).to receive_messages(find_sheets: sheets, open: nil, num_rows: 3, num_cols: cells.size,
                                      last_row: 3, empty_row?: false, close: nil)
    allow(reader).to receive(:read).with(2).and_return(columns)
    allow(reader).to receive(:read).with(3).and_return(cells)
  end

  def log
    handler.instance_variable_get(:@process_log).to_s
  end

  before do
    allow(User).to receive(:find).and_call_original
    allow(User).to receive(:find).with(1).and_return(user)
  end

  describe 'a file with none of the 11 template sheets' do
    let(:upload) do
      double('upload', file: double('file', url: 'stubbed.xlsx'), organization: organization,
                       original_filename: 'stubbed.xlsx', user: user)
    end

    # Characterization: this pins today's behavior until a later ticket decides
    # what an unrecognized template should do. It is the proof that the deleted
    # fallback branch could not run.
    it 'raises at the template definer lookup on the first data row' do
      serve(['Updates'], ['Asset Subtype', 'Asset Tag'], ['Bus', 'TAG-1'])

      expect { handler.process(upload) }.to raise_error(NoMethodError, /asset_tag_column_number/)
    end
  end

  describe 'a Revenue Vehicles template row' do
    # The real definer supplies the column numbers and the message list; only
    # set_initial_asset, set_columns and set_events are stubbed. The asset they
    # would build from the row's cells is built by the :revenue_vehicle factory
    # instead, so the example does not need every lookup a full row reads.
    let!(:policy) { create(:policy, organization: organization, parent: create(:parent_policy)) }
    let!(:upload) do
      u = Upload.new(organization: organization, user: user, original_filename: 'stubbed.xlsx',
                     file_content_type_id: 1, file_status_type_id: 1, force_update: false)
      u.generate_object_key(:object_key)
      # No file is stored: the column is written past the uploader, and
      # SpreadsheetReader is stubbed.
      u.send(:write_attribute, :file, 'stubbed.xlsx')
      u.save(validate: false)
      u
    end
    let!(:proto_asset) { build(:revenue_vehicle, organization: organization) }
    let(:definer) { TransitRevenueVehicleTemplateDefiner.new }
    let(:asset_tag) { "P2-#{SecureRandom.hex(4)}" }

    before do
      allow(TransitRevenueVehicleTemplateDefiner).to receive(:new).and_return(definer)
      allow(definer).to receive(:set_initial_asset).and_return(proto_asset)
      allow(definer).to receive(:set_columns) { definer.instance_variable_set(:@add_processing_message, []) }
      allow(definer).to receive(:set_events) { definer.instance_variable_set(:@add_processing_message, []) }

      cells = Array.new(definer.subtype_column_number + 1)
      cells[definer.asset_tag_column_number] = asset_tag
      cells[definer.subtype_column_number]   = AssetSubtype.find(proto_asset.asset_subtype_id).name
      serve(['Instructions', 'Revenue Vehicles'], Array.new(cells.size), cells)
    end

    it 'runs through the handler with Asset hidden' do
      hide_legacy_asset

      expect { handler.process(upload) }.not_to raise_error

      expect(definer).to have_received(:set_columns).with(proto_asset, anything, anything)
      expect(definer).to have_received(:set_events).with(proto_asset, anything, anything, upload)
      expect(proto_asset.asset_tag).to eq(asset_tag)
      expect(log).to include("Processing row[3]")
      expect(log).not_to include('Too many errors')
    end
  end
end
