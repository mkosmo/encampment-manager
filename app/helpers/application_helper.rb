module ApplicationHelper
  def staff_attendee_link(event, person)
    permissions = policy(event)
    name = person.staff_name
    return name unless permissions.accountability? && permissions.operations.allows?("details", person.id)

    @staff_attendee_ids ||= {}
    ids = @staff_attendee_ids[event.id] ||= event.attendees.pluck(:person_id, :id).to_h
    return name unless ids.key?(person.id)

    link_to name, event_attendee_path(event, person.capid.presence || ids.fetch(person.id)),
      class: "text-cap underline print:no-underline print:text-black"
  end

  def directory_phone(value)
    digits = value.to_s.delete(" ().-")
    digits.match?(/\A[0-9]{10}\z/) ? number_to_phone(digits, area_code: true) : value
  end

  def event_breadcrumbs(*parents, event: @event, &block)
    links = [ [ "Events", events_path ] ]
    if event&.persisted?
      links << [ event.name_in_database, event_path(event.slug_in_database || event.id) ]
    end
    breadcrumbs(*links, *parents, &block)
  end

  def breadcrumbs(*parents, &block)
    render "shared/breadcrumbs", links: parents.compact, current: content_for(:title),
      actions: (capture(&block) if block)
  end
end
