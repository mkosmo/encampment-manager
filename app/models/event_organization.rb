class EventOrganization < ApplicationRecord
  has_paper_trail

  belongs_to :event
  belongs_to :parent, class_name: "EventOrganization", optional: true, inverse_of: :children
  has_many :children, class_name: "EventOrganization", foreign_key: :parent_id,
    inverse_of: :parent, dependent: :restrict_with_error
  has_many :training_sessions, dependent: :restrict_with_error
  has_many :students, dependent: :restrict_with_error
  has_many :staff_assignments, dependent: :restrict_with_error

  normalizes :name, with: ->(value) { value.strip.presence }
  validates :name, presence: true, uniqueness: { scope: %i[event_id parent_id], case_sensitive: false }
  validate :valid_parent, if: :parent_id?
  validate :keep_assigned_students
  after_destroy { event.event_permission_grants.where(recipient: "organization:#{id}").destroy_all }

  # Use full paths to distinguish, for example, two flights with the same name.
  def self.paths(except: nil)
    children = order(:name).group_by(&:parent_id)
    paths = {}
    pending = children.fetch(nil, []).reverse
    until pending.empty?
      node = pending.pop
      next if node == except

      paths[node.id] = [ paths[node.parent_id], node.name ].compact.join(" › ")
      pending.concat(children.fetch(node.id, []).reverse)
    end
    paths
  end

  private
    def valid_parent
      parents = EventOrganization.where(event_id: event_id).pluck(:id, :parent_id).to_h
      visited = Set.new([ id ])
      cursor = parent_id
      while cursor
        unless parents.key?(cursor) && visited.add?(cursor)
          errors.add(:parent, "must be in this event and outside this branch")
          break
        end
        cursor = parents[cursor]
      end
    end

    def keep_assigned_students
      if persisted? && !student_assignable? && student_assignable_changed? && students.exists?
        errors.add(:base, "Reassign students before disabling student assignments.")
      end
    end
end
