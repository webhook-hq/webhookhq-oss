# A hash of HTTP headers edited as name/value rows (the key-value form rows). Declares
# `<prefix>header_pairs` / `=` for the form and validates names, values and reserved headers.
#
#   header_pairs_for :headers, reserved: %w[host], reason: "it's set for every request"
#   # destination.header_pairs = [{ "name" => "X-Api-Key", "value" => "abc" }]
module HeaderPairs
  extend ActiveSupport::Concern

  NAME = /\A[A-Za-z0-9!#$%&'*+.^_`|~-]{1,100}\z/
  MAX = 20

  class_methods do
    def header_pairs_for(attribute, reserved:, reason:, reserved_prefixes: [])
      pairs = attribute.to_s.sub(/headers\z/, "header_pairs")

      define_method(pairs) do
        instance_variable_get(:"@#{pairs}") || public_send(attribute).to_h.map { |name, value| { "name" => name, "value" => value } }
      end

      define_method(:"#{pairs}=") do |rows|
        rows = Array(rows).map { |row| row.to_h.stringify_keys.slice("name", "value").transform_values { |v| v.to_s.strip } }
        instance_variable_set(:"@#{pairs}", rows)
        parse_errors = instance_variable_set(:"@#{pairs}_errors", [])
        public_send(:"#{attribute}=", rows.each_with_object({}) do |row, parsed|
          next if row["name"].blank? && row["value"].blank?
          next parse_errors << "need a name for the value “#{row["value"].truncate(20)}”" if row["name"].blank?
          next parse_errors << "#{row["name"]} is listed twice" if parsed.keys.any? { |name| name.casecmp?(row["name"]) }

          parsed[row["name"]] = row["value"]
        end)
      end

      validate do
        headers = public_send(attribute).to_h
        Array(instance_variable_get(:"@#{pairs}_errors")).each { |message| errors.add(attribute, message) }
        errors.add(attribute, "can be at most #{MAX}") if headers.size > MAX
        headers.each do |name, value|
          lower = name.downcase
          if !name.match?(NAME) then errors.add(attribute, "“#{name.truncate(40)}” isn't a valid header name")
          elsif reserved.include?(lower) || reserved_prefixes.any? { |prefix| lower.start_with?(prefix) }
            errors.add(attribute, "can't set #{name}: #{reason}")
          elsif value.to_s.match?(/[\r\n\0]/) || value.to_s.length > 4_000
            errors.add(attribute, "#{name} has an invalid value")
          end
        end
      end
    end
  end
end
