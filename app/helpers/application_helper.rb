module ApplicationHelper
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
