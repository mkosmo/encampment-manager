module CommandDashboardsHelper
  def command_roster_path(options = {})
    return unless @permissions && @permissions.operations.person_ids("dashboard").nil?

    event_accountability_path(@event, window: "all", anchor: "attendee-list", **options)
  end

  def command_metric(label, value, path = nil, alert: false)
    classes = "flex items-center justify-between gap-3 border-b border-mist py-2 last:border-0"
    classes += " text-scarlet" if alert && value.positive?
    title = tag.span(label, class: ("underline underline-offset-4" if path))
    content = title + tag.strong(value, class: "text-xl tabular-nums")
    path ? link_to(content, path, class: classes) : tag.div(content, class: classes)
  end
end
