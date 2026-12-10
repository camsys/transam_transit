require 'rails_helper'

# TTPLAT-3132: ServiceLifeConsumedReport queried the legacy assets table. Its
# reports row is deleted by a data migration so that /reports/<id> becomes a
# 404 (Report.find raises RecordNotFound) instead of constantizing a dead class.
#
# There is no data migration spec elsewhere in these repos. In the dummy app the
# engine's append_migrations initializer is skipped (the dummy lives under the
# engine root), so data migrations are never on its path. The spec loads the
# migration file itself and calls #up on an instance.
RSpec.describe 'DeleteServiceLifeConsumedReport data migration' do

  def migration
    path = Dir[TransamTransit::Engine.root.join('db', 'data_migrations', '*_delete_service_life_consumed_report.rb').to_s].first
    raise LoadError, 'no *_delete_service_life_consumed_report.rb in db/data_migrations' if path.nil?
    load path
    DeleteServiceLifeConsumedReport.new
  end

  # No :report factory in transit, so rows are found or created with the
  # minimum the reports table needs: its NOT NULL columns without defaults.
  def ensure_report(class_name, name)
    Report.find_by(class_name: class_name) ||
      Report.create!(report_type: ReportType.first, name: name, description: name, class_name: class_name,
                     view_name: 'generic_chart', active: false)
  end

  context 'with a ServiceLifeConsumedReport row present' do
    let!(:dead_report)  { ensure_report('ServiceLifeConsumedReport', 'Useful Life Consumed Report') }
    let!(:other_report) { ensure_report('AssetConditionReport', 'Asset Condition Report') }

    it 'deletes that row and leaves other reports alone' do
      migration.up

      expect(Report.exists?(dead_report.id)).to be false
      expect(Report.find_by(class_name: 'ServiceLifeConsumedReport')).to be_nil
      expect(Report.exists?(other_report.id)).to be true
    end

    it 'does not raise when run twice' do
      m = migration
      expect { m.up; m.up }.not_to raise_error
      expect(Report.find_by(class_name: 'ServiceLifeConsumedReport')).to be_nil
    end
  end

  context 'with no ServiceLifeConsumedReport row' do
    before(:each) { Report.where(class_name: 'ServiceLifeConsumedReport').delete_all }

    it 'does not raise' do
      expect { migration.up }.not_to raise_error
    end
  end
end
