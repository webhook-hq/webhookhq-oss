require "rails_helper"

RSpec.describe "App layout" do
  before do
    host! app_host
    get "/sign-in"
  end

  it "loads the app's assets" do
    expect(response.body).to match(%r{/assets/application-[\w-]+\.css})
  end
end
