require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "passwords must be at least eight characters" do
    user = User.new(email: "length@example.org", password: "1234567")
    assert_not user.valid?
    assert user.errors.of_kind?(:password, :too_short)
    user.password = "12345678"
    assert user.valid?, user.errors.full_messages.join(", ")
  end

  test "user versions omit password hashes and Devise tokens" do
    user = User.new(email: "audit@example.org", password: "example-password")
    user.skip_confirmation!
    user.assign_attributes(reset_password_token: "reset-secret", confirmation_token: "confirm-secret",
      unlock_token: "unlock-secret")
    user.save!
    user.update!(sign_in_count: 1)

    assert_equal %w[create update], user.versions.map(&:event)
    user.versions.each do |version|
      assert_predicate version.transaction_id, :present?
      refute_match(/encrypted_password|reset_password_token|confirmation_token|unlock_token/,
        [ version.object, version.object_changes ].join)
    end
  end
end
