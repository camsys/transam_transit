require 'rails_helper'

# TTPLAT-3132: for a user with more than one organization, the new-asset form
# opened from a parent asset takes the parent's organization from a TransamAsset
# lookup, not the legacy Asset class (whose assets table has been frozen since
# 2019).
#
# Hiding Asset: hide_const alone is not enough in the dummy app. The classic
# autoloader still finds app/models/asset.rb and raises LoadError. Blocking the
# file lookup as well gives the NameError that production raises once asset.rb
# is gone.
describe "assets/new_asset.html.haml", :type => :view do

  def hide_legacy_asset
    hide_const('Asset')
    allow(ActiveSupport::Dependencies).to receive(:search_for_file).and_wrap_original do |m, path_suffix|
      path_suffix == 'asset' ? nil : m.call(path_suffix)
    end
  end

  # Created before Asset is hidden, so only the view runs without it.
  let!(:organization)       { create(:organization) }
  let!(:other_organization) { create(:organization) }
  let!(:parent) do
    create(:policy, organization: organization, parent: create(:parent_policy))
    TransamAsset.find_by(object_key: create(:revenue_vehicle, organization: organization).object_key)
  end

  before do
    assign(:organization_list, [organization.id, other_organization.id])
    # parent_id is a transam_assets key, as AssetsController#new reads it.
    controller.params[:parent_id] = parent.id.to_s
  end

  shared_examples 'form for a child of a survivor asset' do
    it "takes the organization from the survivor parent and passes parent_id through" do
      render template: 'assets/new_asset'

      # Capybara 2.6's :field selector skips hidden inputs, so match them by CSS.
      expect(rendered).to have_css("input[type=hidden][name=organization_id][value='#{parent.organization_id}']", visible: false)
      expect(rendered).to have_css("input[type=hidden][name=parent_id][value='#{parent.id}']", visible: false)
    end
  end

  context 'with Asset present' do
    it_behaves_like 'form for a child of a survivor asset'
  end

  context 'with Asset hidden' do
    before { hide_legacy_asset }
    it_behaves_like 'form for a child of a survivor asset'
  end
end
