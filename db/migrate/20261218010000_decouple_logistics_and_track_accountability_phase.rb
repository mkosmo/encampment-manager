class DecoupleLogisticsAndTrackAccountabilityPhase < ActiveRecord::Migration[8.2]
  def up
    add_column :events, :accountability_phase, :string, null: false, default: "preparation"
    execute "UPDATE events SET accountability_phase = 'in_processing' WHERE processing_started_at IS NOT NULL"

    add_reference :equipment_issues, :event, type: :uuid, foreign_key: true
    add_reference :equipment_issues, :person, type: :uuid, foreign_key: true
    execute <<~SQL
      UPDATE equipment_issues AS issues
      SET event_id = attendees.event_id, person_id = attendees.person_id
      FROM attendees WHERE attendees.id = issues.attendee_id
    SQL
    change_column_null :equipment_issues, :event_id, false
    change_column_null :equipment_issues, :person_id, false
    remove_reference :equipment_issues, :attendee, type: :uuid, foreign_key: true
  end

  def down
    add_reference :equipment_issues, :attendee, type: :uuid, foreign_key: true
    execute <<~SQL
      UPDATE equipment_issues AS issues SET attendee_id = attendees.id
      FROM attendees WHERE attendees.event_id = issues.event_id AND attendees.person_id = issues.person_id
    SQL
    if select_value("SELECT 1 FROM equipment_issues WHERE attendee_id IS NULL LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Equipment is assigned to people outside an attendee roster."
    end

    change_column_null :equipment_issues, :attendee_id, false
    remove_reference :equipment_issues, :event, type: :uuid, foreign_key: true
    remove_reference :equipment_issues, :person, type: :uuid, foreign_key: true
    remove_column :events, :accountability_phase
  end
end
