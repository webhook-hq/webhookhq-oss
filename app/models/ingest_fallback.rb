# Where a webhook goes when Postgres can't take it, so ingest can still answer 200 (decision
# 0002): a spool directory on the server. IngestSpoolReplayJob moves its webhooks into Postgres
# once the database is back. Each file holds the event attributes as JSON, with the body
# Base64-encoded. Never logs bodies or headers, only classes.
#
# In Docker the spool is a named volume (ingest-spool in compose.yaml), shared by the web
# process that writes it and the jobs process that replays it, so it outlives upgrades.
module IngestFallback
  class << self
    def directory = Rails.root.join("tmp/ingest-spool")

    # Public: Keeps a webhook Postgres couldn't take, in the spool.
    #
    # attributes - The Hash of event attributes (Ingest::Receiver.store's).
    #
    # Examples
    #
    #   IngestFallback.store(attributes)  # => { fallback: "spool" }
    #
    # Returns the Hash of key=value pairs for the ingest line: :fallback ("spool", or "lost" when
    #   the spool couldn't keep it, with :spool_error, the error's class). Never raises, so
    #   ingest still answers.
    def store(attributes)
      spool(encode(attributes))
    rescue JSON::GeneratorError, EncodingError => e
      { fallback: "lost", spool_error: e.class.name }
    end

    # Public: Tells whether the spool can be written, by writing and deleting a file in it.
    # Checked when production boots (config/initializers/ingest_spool.rb).
    #
    # Returns true or false.
    def spool_writable?
      FileUtils.mkdir_p(directory)
      probe = directory.join(".writable-#{SecureRandom.hex(4)}")
      File.binwrite(probe, "")
      File.delete(probe)
      true
    rescue SystemCallError, IOError
      false
    end

    # Public: Hands over the spool's webhooks as event attributes, oldest first. Each is deleted
    # once the block has stored it; if the block raises, the replay stops and that webhook stays.
    #
    # Yields the Hash of event attributes (symbol keys, body decoded) for each kept webhook.
    #
    # Returns nothing.
    def replay
      Dir.glob(directory.join("*.json")).sort.each do |path|
        yield decode(File.binread(path))
        File.delete(path)
      end
    end

    private

    def encode(attributes)
      JSON.generate(attributes.merge(received_at: attributes[:received_at]&.utc&.iso8601(6),
                                     body: attributes[:body] && Base64.strict_encode64(attributes[:body])))
    end

    def decode(message)
      attributes = JSON.parse(message, symbolize_names: true)
      attributes[:body] = Base64.strict_decode64(attributes[:body]) if attributes[:body]
      attributes
    end

    # Written under a temporary name and then renamed, so a replay never reads half a file.
    def spool(message)
      FileUtils.mkdir_p(directory)
      path = directory.join("#{Time.current.strftime("%Y%m%d%H%M%S%6N")}-#{SecureRandom.hex(4)}.json")
      File.binwrite("#{path}.tmp", message)
      File.rename("#{path}.tmp", path)
      { fallback: "spool" }
    rescue SystemCallError, IOError => e
      { fallback: "lost", spool_error: e.class.name }
    end
  end
end
