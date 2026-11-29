require "rails_helper"

# Public files are cached for a year (config/environments/production.rb), so a changed icon gets
# a new file name; this keeps every layout's links pointing at files that exist.
RSpec.describe "Icons" do
  def icon_links
    Nokogiri::HTML(response.body).css("link[rel=icon], link[rel=apple-touch-icon]").map { it["href"] }
  end

  it "links the app's icons to files in public/" do
    host! app_host
    get "/sign-in"

    expect(icon_links).to contain_exactly("/icon-bracket.png", "/icon-bracket.svg", "/apple-touch-icon-bracket.png")
      .and(all(satisfy { Rails.public_path.join(it.delete_prefix("/")).file? }))
  end
end
