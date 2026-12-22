module AuditLogsHelper
  def audit_value(value)
    case value
    when Time, ActiveSupport::TimeWithZone, DateTime
      value.in_time_zone("UTC").strftime("%d %b %Y %H:%M:%S UTC")
    when Date
      value.strftime("%d %b %Y")
    when Array
      value.join(", ").presence&.truncate(120) || "—"
    when nil
      "—"
    else
      value.to_s.truncate(120)
    end
  end
end
