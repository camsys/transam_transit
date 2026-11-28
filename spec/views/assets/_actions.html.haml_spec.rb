require 'rails_helper'

# TTPLAT-3113: the asset show page's Actions menu must render for a survivor asset with no
# dependents. Before the Facility Rollup Wizard was retired, assets/_transit_detail_actions
# evaluated SupportFacility and TransitFacility here, which raises NameError once I.6
# deletes those classes.
describe "assets/_actions.html.haml", :type => :view do
  it 'renders the Actions menu, including the Edit submenu, for a survivor facility with no dependents' do
    admin = create(:admin)
    allow(controller).to receive(:current_ability).and_return(Ability.new(admin))
    create(:policy, organization: admin.organization, parent: create(:parent_policy))
    facility = create(:facility, organization: admin.organization)
    expect(facility.dependents.count).to eq(0)
    # The Update submenu walks event_classes, and AppraisalUpdateEvent's default_scope needs an
    # AssetEventType row that transit's dummy does not seed. Not this spec's concern: the Edit
    # submenu, which renders the module *_detail_actions partials, is what is under test.
    allow(facility).to receive(:event_classes).and_return([])

    assign(:asset, facility)
    assign(:organization, admin.organization)
    render 'assets/actions'

    expect(rendered).to have_content('Actions')
    expect(rendered).to have_content('Edit')
    expect(rendered).not_to have_content('Facility Rollup Wizard')
  end
end
