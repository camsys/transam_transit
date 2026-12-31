require 'rails_helper'

# TTPLAT-3113: can_copy? decides by the AssetType#class_name string and no longer
# constantizes it, so it survives the I.6 deletion of the legacy asset classes.
# The module is mixed into PolicyAssetSubtypeRule by config/initializers/transam.rb.
RSpec.describe PolicyAssetSubtypeRule, type: :model do
  describe '#can_copy?' do
    let(:parent_policy) { create(:policy) }

    def rule_for(class_name, policy: parent_policy, fuel_type_id: nil)
      asset_type = create(:asset_type, name: "3113 #{class_name}", description: "3113 #{class_name}", class_name: class_name)
      subtype = create(:asset_subtype, asset_type: asset_type, name: "3113 #{class_name} subtype")
      PolicyAssetSubtypeRule.new(policy: policy, asset_subtype_id: subtype.id, fuel_type_id: fuel_type_id)
    end

    %w(Vehicle SupportVehicle RailCar Locomotive).each do |class_name|
      it "is true for a #{class_name} rule on a top-level policy with no fuel type" do
        expect(rule_for(class_name).can_copy?).to be true
      end
    end

    it 'is false for an asset type outside the fuel-type list' do
      expect(rule_for('TransitFacility').can_copy?).to be false
    end

    it 'is false for a rule on a policy that has a parent' do
      child_policy = create(:policy, parent_id: parent_policy.id)
      expect(rule_for('Vehicle', policy: child_policy).can_copy?).to be false
    end

    it 'is false for a rule that already has a fuel type' do
      expect(rule_for('Vehicle', fuel_type_id: FuelType.first.id).can_copy?).to be false
    end

    it 'is false, and does not raise, when class_name names no class' do
      rule = rule_for('NoSuchClass')
      expect { rule.can_copy? }.not_to raise_error
      expect(rule.can_copy?).to be false
    end
  end
end
