class DeleteServiceLifeConsumedReport < ActiveRecord::DataMigration
  def up
    Report.find_by(class_name: 'ServiceLifeConsumedReport')&.destroy
  end
end
