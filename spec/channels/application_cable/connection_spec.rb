require "rails_helper"

RSpec.describe ApplicationCable::Connection do
  it "connects signed-in users" do
    user = create(:user)
    connect "/cable", env: { "warden" => instance_double(Warden::Proxy, user: user) }

    expect(connection.current_user).to eq(user)
  end

  it "connects anonymous visitors without a user (they can only follow signed stream names)" do
    connect "/cable", env: { "warden" => instance_double(Warden::Proxy, user: nil) }

    expect(connection.current_user).to be_nil
  end
end
