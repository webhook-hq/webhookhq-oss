# Daily partitions of the events and deliveries tables: events_20261027 and deliveries_20261027
# hold what was received that day (UTC; a delivery uses its event's received_at). Both tables
# share days, so retention drops them together. EventPartitionsJob calls ensure! hourly so the
# next week's partitions always exist. Rows that landed in a default partition before their
# day's partition existed (a fresh database, or the job not running) are moved into it when it's
# created, so creating it never fails.
module EventPartitions
  DAYS_AHEAD = 7
  TABLES = %w[events deliveries].freeze
  LOCK_KEY = 7_240_301 # one runner at a time: servers booting together, or a boot during the hourly job

  module_function

  def ensure!(from: Date.current - 1, to: Date.current + DAYS_AHEAD)
    Event.transaction do
      connection.execute("SELECT pg_advisory_xact_lock(#{LOCK_KEY})")
      (from..to).each { |day| create(day) }
    end
  end

  def name(day, table = "events") = "#{table}_#{day.strftime("%Y%m%d")}"

  def exists?(day, table = "events")
    connection.select_value("SELECT to_regclass(#{connection.quote(name(day, table))})::text").present?
  end

  def create(day)
    TABLES.each { |table| create_partition(table, day.to_date) }
  end

  # Public: Lists the days with a daily partition before a day, in either table.
  #
  # day - The Date to look before.
  #
  # Returns an Array of Dates, oldest first.
  def before(day)
    connection.select_values(<<~SQL).filter_map { |name| Date.strptime(name[/\d{8}\z/], "%Y%m%d") rescue nil }.uniq.select { |d| d < day }.sort
      SELECT child.relname FROM pg_inherits
      JOIN pg_class parent ON parent.oid = pg_inherits.inhparent
      JOIN pg_class child ON child.oid = pg_inherits.inhrelid
      WHERE parent.relname IN ('events', 'deliveries') AND child.relname ~ '^(events|deliveries)_2[0-9]{7}$'
    SQL
  end

  def drop(day)
    TABLES.each { |table| connection.execute("DROP TABLE IF EXISTS #{connection.quote_table_name(name(day, table))}") }
  end

  def create_partition(table, day)
    return if exists?(day, table)

    raise ArgumentError, "not a partitioned table: #{table}" unless TABLES.include?(table)

    partition = connection.quote_table_name(name(day, table))
    parent = connection.quote_table_name(table)
    default = connection.quote_table_name("#{table}_default")
    from, to = connection.quote(day.iso8601), connection.quote((day + 1).iso8601)
    range = "received_at >= #{from} AND received_at < #{to}"

    Event.transaction do
      if connection.select_value("SELECT EXISTS (SELECT 1 FROM #{default} WHERE #{range})")
        connection.execute("CREATE TABLE #{partition} (LIKE #{parent} INCLUDING DEFAULTS INCLUDING CONSTRAINTS)")
        connection.execute("INSERT INTO #{partition} SELECT * FROM #{default} WHERE #{range}")
        connection.execute("DELETE FROM #{default} WHERE #{range}")
        connection.execute("ALTER TABLE #{parent} ATTACH PARTITION #{partition} FOR VALUES FROM (#{from}) TO (#{to})")
      else
        connection.execute("CREATE TABLE #{partition} PARTITION OF #{parent} FOR VALUES FROM (#{from}) TO (#{to})")
      end
    end
  end

  def connection = Event.connection
end
