# Supply credentials through the environment. Reruns only fill missing settings.
Setting.transaction do
  {
    "capwatch.enabled" => "false",
    "capwatch.orgid" => "362",
    "capwatch.unitonly" => "0"
  }.each do |key, value|
    Setting.find_or_create_by!(key: key) { |setting| setting.value = value }
  end

  {
    "capwatch.username" => ENV["CAPWATCH_CAPID"],
    "capwatch.password" => ENV["CAPWATCH_PASSWORD"]
  }.each do |key, value|
    next if value.blank?

    Setting.find_or_create_by!(key: key) do |setting|
      setting.value = value
      setting.secret = true
    end
  end
end
