class AddStateGrantIdentifierToServiceVehicles < ActiveRecord::Migration[5.2]
  def up
    add_column :service_vehicles, :state_grant_identifier, :string
  end

  def down
    remove_column :service_vehicles, :state_grant_identifier
  end
end
