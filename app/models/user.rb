class User < ApplicationRecord
  devise :database_authenticatable, :recoverable, :rememberable, :validatable,
         :confirmable, :lockable, :timeoutable, :trackable

  has_paper_trail skip: %i[
    encrypted_password reset_password_token confirmation_token unlock_token
  ]
end
