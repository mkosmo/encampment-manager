class AccountInvitation < ApplicationRecord
  belongs_to :director_event, class_name: "Event", optional: true
  belongs_to :person
  belongs_to :inviter, class_name: "User"
  has_paper_trail
  self.filter_attributes += [ :email ]

  # Keep bearer tokens out of the database, jobs and version history.
  generates_token_for :activation, expires_in: 72.hours do
    generation
  end

  def self.delivery_configured?
    return true unless Rails.env.production?
    return false if ENV["MAIL_FROM"].blank?
    return ENV["SMTP2GO_API_KEY"].present? if ActionMailer::Base.delivery_method == :smtp2go

    %w[SMTP_ADDRESS SMTP_USERNAME SMTP_PASSWORD].all? { |key| ENV[key].present? }
  end

  def pending?
    !status.in?(%w[accepted revoked])
  end

  def available?
    status.in?(%w[queued sent]) && expires_at.future? &&
      !User.exists?(person_id: person_id) &&
      InvitationAddress.lookup([ person.capid ])[person.capid] == email &&
      inviter_authorized?
  end

  def inviter_authorized?
    return AccountPolicy.new(inviter, person).manage? unless director_event_id

    director_event && AccountPolicy::DirectorScope.new(inviter, director_event).resolve.exists?(id: person_id)
  end

  def accept!(token, password, confirmation)
    with_lock do
      raise ActiveRecord::RecordNotFound unless self.class.find_by_token_for(:activation, token) == self && available?

      user = User.new(person: person, email: email, password: password, password_confirmation: confirmation)
      user.skip_confirmation!
      PaperTrail.request(whodunnit: "invitation:#{id}") do
        user.save!
        update!(status: "accepted", generation: generation + 1)
      end
    end
  end
end
