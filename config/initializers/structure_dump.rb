# Daily partitions (events_20261027, deliveries_20261027 ...) are created and dropped at runtime by
# EventPartitions, so they're left out of db/structure.sql: it keeps only the partitioned parent
# and the default partition, instead of changing every day.
ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags = [ "--exclude-table=public.events_2*", "--exclude-table=public.deliveries_2*" ]
