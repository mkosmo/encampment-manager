class AddEditorToMemberNotes < ActiveRecord::Migration[8.2]
  def change
    add_reference :member_notes, :edited_by, type: :uuid
    add_column :member_notes, :edited_at, :datetime
  end
end
