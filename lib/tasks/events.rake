namespace :events do
  desc "Create the coming days' event partitions (also run hourly by EventPartitionsJob)"
  task partitions: :environment do
    EventPartitions.ensure!
  end
end
