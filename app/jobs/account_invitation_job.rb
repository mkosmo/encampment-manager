class AccountInvitationJob < ApplicationJob
  def perform(id, generation)
    invitation = AccountInvitation.find(id)
    PaperTrail.request(whodunnit: invitation.inviter_id.to_s) do
      invitation.with_lock do
        next unless invitation.generation == generation && invitation.status == "queued"
        unless invitation.available?
          invitation.update!(status: "blocked")
          next
        end
        AccountMailer.invitation(invitation).deliver_now
        invitation.update!(status: "sent")
      end
    end
  rescue StandardError
    if invitation
      PaperTrail.request(whodunnit: invitation.inviter_id.to_s) do
        invitation.with_lock do
          invitation.update!(status: "failed") if invitation.generation == generation && invitation.status == "queued"
        end
      end
    end
    raise
  end
end
