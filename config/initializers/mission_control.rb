# Key-based filters cannot cover positional recovery tokens or serialized mail.
module FilterSensitiveJobArguments
  def job_arguments(job)
    return "[FILTERED]" if %w[AccountHelpJob AccountInvitationJob ActionMailer::MailDeliveryJob].include?(job.job_class_name)

    super
  end
end

Rails.application.config.to_prepare do
  MissionControl::Jobs::JobsHelper.prepend(FilterSensitiveJobArguments)
end
