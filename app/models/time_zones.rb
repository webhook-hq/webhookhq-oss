# Time zones people can choose for showing times (Organization#time_zone, User#time_zone).
# Stored as IANA names (Asia/Kolkata), which is also what browsers report. Everything is stored
# and processed in UTC regardless.
module TimeZones
  module_function

  def valid?(name) = name.present? && TZInfo::Timezone.all_identifiers.include?(name)

  # Public: Lists the zones for a select, ordered by offset, with Rails' city names grouped per
  # zone.
  #
  # include - An IANA name String to add when it has no Rails name (e.g. one a browser
  #           reported), so a saved value always shows (default: nil).
  #
  # Examples
  #
  #   TimeZones.options.find { |_, name| name == "Asia/Kolkata" }
  #   # => ["(GMT+05:30) Chennai, Kolkata, Mumbai, New Delhi", "Asia/Kolkata"]
  #
  # Returns an Array of [label, IANA name] String pairs.
  def options(include: nil)
    zones = ActiveSupport::TimeZone.all.group_by { |zone| zone.tzinfo.name }
    options = zones.map do |name, named|
      [ "(GMT#{named.first.formatted_offset}) #{named.map(&:name).join(", ")}", name, named.first.utc_offset ]
    end
    if include.present? && valid?(include) && zones.exclude?(include)
      zone = ActiveSupport::TimeZone[include]
      options << [ "(GMT#{zone.formatted_offset}) #{include}", include, zone.utc_offset ]
    end
    options.sort_by { |label, _, offset| [ offset, label ] }.map { |label, name, _| [ label, name ] }
  end
end
