require "rails_helper"

# config/recurring.yml lists only jobs that exist: Solid Queue's scheduler skips a task whose
# class is gone, so a deleted job would silently never run.
RSpec.describe "Recurring jobs (config/recurring.yml)", type: :job do
  config = YAML.safe_load_file(Rails.root.join("config/recurring.yml"), aliases: true)

  %w[development production].each do |env|
    config.fetch(env).each do |key, options|
      it "has a valid #{key} task in #{env}" do
        task = SolidQueue::RecurringTask.from_configuration(key, **options.symbolize_keys)

        expect([ task.valid?, task.errors.full_messages ]).to eq [ true, [] ]
      end
    end
  end
end
