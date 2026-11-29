require "rails_helper"

# How production sends email (config/environments/production.rb): SMTP, or none. The file is
# loaded into a stand-in configuration, so nothing here changes the test environment's.
RSpec.describe "Mail" do
  # Records what production.rb sets; any setting it reads that wasn't set is a nested recorder.
  let(:config) do
    Class.new(ActiveSupport::OrderedOptions) do
      def method_missing(name, *args)
        return super if args.any? || name.end_with?("=", "!", "?")

        key?(name) ? self[name] : (self[name] = self.class.new)
      end

      def respond_to_missing?(*) = true
    end.new
  end
  let(:variables) { {} }

  around do |example|
    names = %w[WHQ_SMTP]
    saved = ENV.to_h.slice(*names)
    names.each { |name| ENV.delete(name) }
    ENV.update(variables)
    example.run
  ensure
    names.each { |name| ENV.delete(name) }
    ENV.update(saved)
  end

  before do
    file = Rails.root.join("config/environments/production.rb").to_s
    application = Struct.new(:config) { def configure(&) = instance_eval(&) }.new(config)
    allow(Rails).to receive(:application).and_return(application)
    load file
    allow(Rails).to receive(:application).and_call_original
  end

  context "without an SMTP server" do
    it "sends no email" do
      expect(config.action_mailer.perform_deliveries).to be(false)
    end
  end

  context "with an SMTP server" do
    let(:variables) { { "WHQ_SMTP" => '{"address": "smtp.example.com", "port": 587, "user_name": "whq", "password": "secret", "authentication": "plain"}' } }

    it "delivers through it, with short timeouts" do
      expect([ config.action_mailer.delivery_method, config.action_mailer.smtp_settings ])
        .to eq([ :smtp, { open_timeout: 5, read_timeout: 10, address: "smtp.example.com", port: 587, user_name: "whq", password: "secret", authentication: "plain" } ])
    end
  end
end
