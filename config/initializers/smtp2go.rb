require_relative "../../lib/smtp2go_delivery"

ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :smtp2go, Smtp2goDelivery
end
