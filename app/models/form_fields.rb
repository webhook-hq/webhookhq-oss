# Reads a form body (application/x-www-form-urlencoded, or multipart/form-data) as the
# name/value list the event page's Form tab shows. Fields keep the order and repeats they were
# sent in, and names stay as sent (`customer[address][city]`, `tags[]`), so the list matches the
# raw body. Only for display: never log what it returns.
class FormFields
  # One form field. value is the decoded text, or nil for a file or binary part; filename is the
  # part's file name for an upload; size is the value's size in bytes.
  Field = Data.define(:name, :value, :filename, :size) do
    def file? = !filename.nil?
  end

  URLENCODED = %r{\Aapplication/x-www-form-urlencoded\b}i
  MULTIPART = %r{\Amultipart/form-data\b}i
  # More rows than anyone reads; the Raw view still has the whole body.
  LIMIT = 1_000

  # Public: Reads the fields of a body, when its content type is a form.
  #
  # body         - The body String as it arrived (any encoding; bytes are read as they are).
  # content_type - The request's Content-Type String, with its parameters (multipart needs the
  #                boundary).
  #
  # Examples
  #
  #   FormFields.parse("MessageStatus=delivered&MessageSid=SM8f2", "application/x-www-form-urlencoded")
  #   # => #<FormFields fields=[#<data Field name="MessageStatus", value="delivered", ...>, ...]>
  #
  # Returns a FormFields, or nil when the body is empty or isn't form data.
  def self.parse(body, content_type)
    return if body.blank?

    case content_type.to_s
    when URLENCODED then new(urlencoded(body.b))
    when MULTIPART then (boundary = boundary(content_type)) && new(multipart(body.b, boundary))
    end
  end

  attr_reader :fields, :count

  def initialize(fields)
    @count = fields.size
    @fields = fields.first(LIMIT)
  end

  # Public: Tells whether some fields were left out (more than LIMIT).
  #
  # Returns true or false.
  def truncated? = count > fields.size

  def self.urlencoded(body)
    body.split("&").filter_map do |pair|
      next if pair.empty?

      name, value = pair.split("=", 2)
      value = decode(value.to_s)
      Field.new(name: decode(name), value:, filename: nil, size: value.bytesize)
    end
  end

  # Percent-decodes, keeping the text as sent when it isn't valid percent-encoding or UTF-8.
  def self.decode(text)
    decoded = URI.decode_www_form_component(text, Encoding::UTF_8)
    decoded.valid_encoding? ? decoded : text.dup.force_encoding(Encoding::UTF_8).scrub
  rescue ArgumentError
    text.dup.force_encoding(Encoding::UTF_8).scrub
  end

  def self.boundary(content_type)
    match = content_type.match(/;\s*boundary=(?:"([^"]+)"|([^;\s]+))/i) or return
    match[1] || match[2]
  end

  # Reads each part's Content-Disposition name (and filename for uploads). Text parts get their
  # value; uploads and parts that aren't UTF-8 only their size.
  def self.multipart(body, boundary)
    delimiter = "--#{boundary}".b
    parts = body.split(delimiter)
    parts.shift # the preamble
    parts.filter_map do |part|
      next if part.start_with?("--") # the closing delimiter and what follows it

      head, content = part.sub(/\A\r?\n/, "").split(/\r?\n\r?\n/, 2)
      next if content.nil?

      content = content.sub(/\r?\n\z/, "")
      disposition = head.lines.find { |line| line.match?(/\Acontent-disposition:/i) }.to_s
      name = disposition_param(disposition, "name") or next
      filename = disposition_param(disposition, "filename")
      text = content.dup.force_encoding(Encoding::UTF_8)
      value = filename.nil? && text.valid_encoding? ? text : nil
      Field.new(name:, value:, filename:, size: content.bytesize)
    end
  end

  def self.disposition_param(disposition, key)
    match = disposition.match(/;\s*#{key}=(?:"((?:\\.|[^"\\])*)"|([^;\s]+))/i) or return
    (match[1]&.gsub(/\\(.)/, '\1') || match[2]).dup.force_encoding(Encoding::UTF_8).scrub
  end

  private_class_method :urlencoded, :decode, :boundary, :multipart, :disposition_param
end
