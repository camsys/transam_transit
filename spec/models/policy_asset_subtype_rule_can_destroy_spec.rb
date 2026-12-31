require 'rails_helper'

# TTPLAT-3113: can_destroy? and used_by_assets? count surviving assets, not the
# legacy assets table: TransamAsset by organization and subtype, and ServiceVehicle
# (which covers RevenueVehicle) when the rule has a fuel type. The module is mixed
# into PolicyAssetSubtypeRule by config/initializers/transam.rb, after core's
# PolicyAssetSubtypeRuleAssetUsage default, and must win over it.
#
# Assets can only be created in an organization whose policy has a parent with
# rules (PolicyAware), so every asset here lives in a child policy's organization.
RSpec.describe PolicyAssetSubtypeRule, type: :model do
  let(:parent_policy)  { create(:parent_policy) }
  let(:child_policy)   { create(:policy, parent: parent_policy) }
  let(:sibling_policy) { create(:policy, parent: parent_policy) }
  let(:child_org)      { child_policy.organization }
  let(:diesel)         { FuelType.find_by(code: 'DF') }
  let(:other_fuel)     { FuelType.where.not(id: diesel.id).first }
  let(:tow_truck)      { AssetSubtype.find_by(name: 'Tow Truck') }
  let(:admin_building) { AssetSubtype.find_by(name: 'Administration Building') }

  def rule_for(policy, subtype_id, fuel_type_id = nil)
    PolicyAssetSubtypeRule.new(policy: policy, asset_subtype_id: subtype_id, fuel_type_id: fuel_type_id)
  end

  describe '#used_by_assets? (transit override)' do
    it "is transit's method, not core's default" do
      expect(PolicyAssetSubtypeRule.instance_method(:used_by_assets?).owner).to eq(TransamTransitPolicyAssetSubtypeRule)
    end

    it "is fuel-aware where core's default is not" do
      create(:service_vehicle, organization: child_org, fuel_type_id: diesel.id)
      rule = rule_for(child_policy, tow_truck.id, other_fuel.id)

      expect(rule.used_by_assets?([child_org.id])).to be false
      # Core's default, called directly on the same rule, ignores fuel type
      expect(PolicyAssetSubtypeRuleAssetUsage.instance_method(:used_by_assets?).bind(rule).call([child_org.id])).to be true
    end

    it 'counts a revenue vehicle, through its service_vehicles row, when the fuel type matches' do
      vehicle = create(:revenue_vehicle, organization: child_org)
      rule = rule_for(child_policy, vehicle.asset_subtype_id, vehicle.fuel_type_id)
      expect(rule.used_by_assets?([child_org.id])).to be true
    end
  end

  describe '#can_destroy?' do
    context 'with no fuel type' do
      it 'is true for a parent rule whose subtype no asset uses' do
        child_policy
        expect(rule_for(parent_policy, admin_building.id).can_destroy?).to be true
      end

      it "is false for a parent rule whose subtype a survivor in a child policy's organization uses" do
        create(:facility, organization: child_org)
        expect(rule_for(parent_policy, admin_building.id).can_destroy?).to be false
      end

      it 'is true for a child rule whose subtype no asset uses' do
        expect(rule_for(child_policy, admin_building.id).can_destroy?).to be true
      end

      it "is false for a child rule whose subtype a survivor in the child's organization uses" do
        create(:facility, organization: child_org)
        expect(rule_for(child_policy, admin_building.id).can_destroy?).to be false
      end

      it 'is true for a child rule whose subtype only another organization uses' do
        create(:facility, organization: sibling_policy.organization)
        expect(rule_for(child_policy, admin_building.id).can_destroy?).to be true
      end
    end

    context 'with a fuel type' do
      it 'is false for a child rule whose subtype and fuel type a revenue vehicle uses' do
        vehicle = create(:revenue_vehicle, organization: child_org)
        expect(rule_for(child_policy, vehicle.asset_subtype_id, vehicle.fuel_type_id).can_destroy?).to be false
      end

      it 'is true for a child rule whose subtype is used only with a different fuel type' do
        vehicle = create(:revenue_vehicle, organization: child_org)
        different = FuelType.where.not(id: vehicle.fuel_type_id).first
        expect(rule_for(child_policy, vehicle.asset_subtype_id, different.id).can_destroy?).to be true
      end

      it "is false for a parent rule whose subtype and fuel type a service vehicle in a child's organization uses" do
        create(:service_vehicle, organization: child_org, fuel_type_id: diesel.id)
        expect(rule_for(parent_policy, tow_truck.id, diesel.id).can_destroy?).to be false
      end
    end
  end
end
