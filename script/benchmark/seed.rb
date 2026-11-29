# Creates the organization and endpoint the ingest benchmark posts to: in.<domain>/bench/github.
# Only for the throwaway benchmark database (script/benchmark/run), never development or production.
abort "Refusing to seed #{ActiveRecord::Base.connection.current_database}" unless ActiveRecord::Base.connection.current_database.end_with?("_bench")

Rails.cache.clear # cached endpoint lookups from an earlier run point at deleted records
EventPartitions.ensure!
organization = Organization.find_or_create_by!(slug: "bench") { |o| o.name = "Bench" }
workspace = organization.workspaces.find_or_create_by!(name: "Default")
workspace.endpoints.find_or_create_by!(slug: "github") { |e| e.assign_attributes(name: "GitHub", organization:) }
puts "Events stored so far: #{Event.count}"
