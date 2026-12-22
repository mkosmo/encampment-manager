module LiveRowsHelper
  # A match only omits markup. The controller still scopes, sorts and authorizes every row.
  def live_row_key(*parts)
    Digest::SHA256.hexdigest([ @event.to_param, Time.zone.name, *parts ].to_json).first(16)
  end

  def known_live_row?(key)
    @known_live_rows ||= if request.headers["X-Background-Poll"] == "1"
      request.headers["X-Roster-Versions"].to_s.split(",").first(350).to_set
    else
      Set.new
    end
    @known_live_rows.include?(key)
  end
end
