require "rails_helper"

RSpec.describe "Header" do
  let(:user) { create(:user) }
  let(:organization) { create(:organization, name: "QA's organization for long names", slug: "qa") }

  before do
    create(:membership, organization:, user:, role: "owner")
    create(:workspace, organization:, name: "Default workspace with a long name", slug: "default")
    sign_in user
  end

  # The left and right edges of the top bar's parts, in order: "/", organization switcher, "/",
  # workspace switcher, then the end (account menu).
  def breadcrumb_boxes
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".wh-topbar > .wh-topbar__divider, .wh-topbar > .wh-switcher-mount > .ant-app .wh-switcher, .wh-topbar__end"))
        .map((el) => { const r = el.getBoundingClientRect(); return [ r.left, r.right ] })
    JS
  end

  def truncated_labels
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".wh-topbar > .wh-switcher-mount > .ant-app .wh-switcher__label"))
        .map((el) => el.scrollWidth > el.clientWidth && getComputedStyle(el).textOverflow === "ellipsis")
    JS
  end

  it "keeps long organization and workspace names apart on a phone, truncated with an ellipsis" do
    page.current_window.resize_to(360, 800)
    visit_app "/qa/default"
    # Only the mounted switchers sit inside Ant Design's .ant-app wrapper; the server-rendered
    # buttons don't, so this waits for React before measuring.
    expect(page).to have_css(".wh-topbar > .wh-switcher-mount > .ant-app .wh-switcher", count: 2, visible: :all)

    boxes = breadcrumb_boxes
    gaps = boxes.each_cons(2).map { |(_, right), (left, _)| left - right }

    expect([ boxes.size, gaps.all? { |gap| gap >= 4 }, boxes.last.last <= 360, truncated_labels ])
      .to eq [ 5, true, true, [ true, true ] ]
  end
end
