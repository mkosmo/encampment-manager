class InvitationAddress
  def self.lookup(capids, issues: {})
    # Compare primary personal emails across all units, including those outside the admin's scope.
    primary_emails = CAPWATCH::MemberContact.where("upper(btrim(record_type)) = 'EMAIL' AND upper(btrim(priority)) = 'PRIMARY'")
    candidates = primary_emails.where(capid: CAPWATCH::Member.where(capid: capids.compact).select(:capid)).group_by(&:capid)
    addresses = candidates.filter_map do |capid, rows|
      email = rows.first.contact.to_s.strip.downcase
      reason = if !rows.one?
        "Multiple primary emails"
      elsif rows.first.do_not_contact
        "Do not contact"
      elsif !email.match?(URI::MailTo::EMAIL_REGEXP)
        "Invalid primary email"
      end
      if reason
        issues[capid] = reason
        next
      end
      [ capid, email ]
    end.to_h
    return {} if addresses.empty?

    shared = primary_emails.where("lower(btrim(contact)) IN (?)", addresses.values)
      .group("lower(btrim(contact))").having("count(distinct capid) > 1")
      .pluck(Arel.sql("lower(btrim(contact))"))
    taken = User.where("lower(email) IN (?)", addresses.values).pluck(:email).map(&:downcase)
    addresses.reject do |capid, email|
      if shared.include?(email)
        issues[capid] = "Shared email"
      elsif taken.include?(email)
        issues[capid] = "Email already linked"
      end
    end
  end
end
