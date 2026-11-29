require "rails_helper"

# Events through to their deliveries: EventProcessor enqueues, Claim leases, Client sends
# (WebMock), Recorder stores the outcome.
RSpec.describe "Forwarding" do
  let(:endpoint) { create(:endpoint) }
  let!(:destination) { create(:destination, endpoint:) }
  let(:url) { "https://api.example.com/webhooks" }

  def receive_event = create(:event, endpoint:, processed_at: nil).tap { EventProcessor.process_batch }

  def send_due
    jobs = Forwarding::Claim.call(50)
    Forwarding::Recorder.record(jobs.map { |job| [ job, Forwarding::Client.deliver(job.request) ] })
    jobs
  end

  def receive_and_send
    receive_event
    send_due
  end

  def retry_due
    make_due
    send_due
  end

  def make_due = DeliveryQueue.update_all(next_attempt_at: 1.second.ago) # rubocop:disable Rails/SkipsModelValidations

  def delivery = Delivery.sole

  it "creates a delivery per destination when an event is processed" do
    create(:destination, endpoint:, url: "https://analytics.example.com/in")
    receive_event

    expect([ Delivery.count, DeliveryQueue.count, Delivery.distinct.pluck(:state) ]).to eq([ 2, 2, [ "pending" ] ])
  end

  it "delivers and records the response" do
    stub_request(:post, url).to_return(status: 200, body: "ok")
    receive_and_send

    expect([ delivery.state, delivery.last_status, delivery.attempts.sole["body"], DeliveryQueue.count ]).to eq([ "succeeded", 200, "ok", 0 ])
  end

  it "retries failures on the schedule, then gives up" do
    stub_request(:post, url).to_return(status: 500)
    receive_and_send
    first_retry = DeliveryQueue.sole.next_attempt_at
    3.times { retry_due }

    expect([ first_retry, delivery.state, delivery.attempts_count ]).to match([ be_within(5.seconds).of(30.seconds.from_now), "failed", 4 ])
  end

  it "succeeds on a retry" do
    stub_request(:post, url).to_return({ status: 503 }, { status: 200 })
    receive_and_send
    retry_due

    expect([ delivery.state, delivery.attempts.pluck("status") ]).to eq([ "succeeded", [ 503, 200 ] ])
  end

  it "sends at most max_in_flight requests to a destination at once" do
    destination.update!(max_in_flight: 2)
    3.times { create(:event, endpoint:, processed_at: nil) }
    EventProcessor.process_batch

    expect([ Forwarding::Claim.call(50).size, Forwarding::Claim.call(50).size ]).to eq([ 2, 0 ])
  end

  it "doesn't lease a delivery twice" do
    receive_event

    expect([ Forwarding::Claim.call(50).size, Forwarding::Claim.call(50).size ]).to eq([ 1, 0 ])
  end

  it "pauses a destination that keeps failing for an hour, and holds its deliveries" do
    stub_request(:post, url).to_return(status: 500)
    destination.update!(consecutive_failures: 9, failing_since: 2.hours.ago)
    receive_and_send
    receive_event

    expect([ destination.reload.paused?, DeliveryQueue.pluck(:next_attempt_at), Forwarding::Claim.call(50) ]).to eq([ true, [ nil, nil ], [] ])
  end

  it "sends waiting deliveries when the destination is resumed" do
    destination.pause!
    receive_event
    destination.resume!

    expect(Forwarding::Claim.call(50).size).to eq(1)
  end

  describe "telling the people who manage the endpoint" do
    # The organization's owner and admin.
    let!(:managers) do
      organization = endpoint.organization
      [ create(:membership, organization:, role: "owner").user, create(:membership, organization:, role: "admin").user ].map { |user| user.to_global_id.to_s }
    end

    before do
      create(:membership, organization: endpoint.organization, role: "member")
      create(:membership, role: "owner") # another organization
    end

    def emails(method) = enqueued_jobs.select { |job| job["arguments"][0..1] == [ "DestinationMailer", method ] }
    def params(method) = emails(method).map { |job| job["arguments"][3]["params"] }
    def recipients(method) = params(method).map { |params| params["user"]["_aj_globalid"] }

    def start_failing
      stub_request(:post, url).to_return(status: 503)
      destination.update!(consecutive_failures: 9, failing_since: 2.hours.ago)
    end

    it "queues the paused email to the organization's owners and admins, and nobody else" do
      start_failing
      receive_and_send

      expect(recipients("paused")).to match_array(managers)
    end

    it "says what failed last and how many deliveries wait" do
      start_failing
      2.times { receive_event }
      send_due

      expect(params("paused").first.slice("waiting", "last_failure")).to eq("waiting" => 2, "last_failure" => "HTTP 503")
    end

    it "doesn't email again when a failure comes back after the destination is paused" do
      start_failing
      2.times { receive_event }
      sent = Forwarding::Claim.call(50).map { |job| [ job, Forwarding::Client.deliver(job.request) ] }
      sent.each { |pair| Forwarding::Recorder.record([ pair ]) }

      expect([ destination.reload.paused?, emails("paused").size ]).to eq([ true, managers.size ])
    end

    it "queues the resumed email to the same people, with how many waiting deliveries are sent" do
      destination.pause!
      receive_event
      destination.resume!

      expect([ recipients("resumed"), params("resumed").first["released"] ]).to match([ match_array(managers), 1 ])
    end

    it "doesn't email when resuming a destination that wasn't paused" do
      destination.resume!

      expect(emails("resumed")).to be_empty
    end
  end

  it "resets the failure streak on success" do
    stub_request(:post, url).to_return(status: 200)
    destination.update!(consecutive_failures: 5, failing_since: 10.minutes.ago)
    receive_and_send

    expect(destination.reload.slice(:consecutive_failures, :failing_since).values).to eq([ 0, nil ])
  end

  it "cancels deliveries whose event is gone" do
    receive_event
    Event.delete_all

    expect([ Forwarding::Claim.call(50), delivery.state, DeliveryQueue.count ]).to eq([ [], "cancelled", 0 ])
  end

  it "cancels pending deliveries when the destination is deleted" do
    receive_event
    destination.destroy!

    expect([ delivery.state, DeliveryQueue.count ]).to eq([ "cancelled", 0 ])
  end

  it "deletes deliveries with the endpoint's events" do
    receive_event
    PurgeEventsJob.perform_now("endpoint_id", endpoint.id)

    expect(Delivery.count).to eq(0)
  end
end
