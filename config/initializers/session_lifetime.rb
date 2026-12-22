# Devise checks inactivity on session fetch. Polling still checks both limits
# but must not advance the last interactive request or renew Remember me.
Warden::Manager.prepend_after_fetch(scope: :user) do |_user, warden, _options|
  warden.env["devise.skip_trackable"] = true if warden.env["HTTP_X_BACKGROUND_POLL"] == "1"
end

Warden::Manager.after_set_user(scope: :user) do |user, warden, options|
  next if options[:store] == false

  session = warden.session(:user)
  if options[:event] != :fetch
    session["started_at"] = Time.current.to_i
    next
  end

  proxy = Devise::Hooks::Proxy.new(warden)
  if proxy.remember_me_is_active?(user)
    # Devise extends cookies on restoration. Also slide on ordinary session use.
    proxy.remember_me(user) unless warden.env["devise.skip_trackable"]
  elsif session["started_at"].to_i <= 18.hours.ago.to_i
    proxy.sign_out(:user)
    throw :warden, scope: :user, message: :timeout
  end
end
