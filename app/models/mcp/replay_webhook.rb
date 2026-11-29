module Mcp
  # replay_webhook: sends a captured webhook again, unchanged, to one of its endpoint's
  # destinations, a public URL, or the token's user's open `whq listen` tunnel, the same way as
  # the dashboard's edit and replay (EditedRequest's address checks, Replay.send!). Every member's
  # personal tokens, and service tokens.
  #
  # Nothing is sent until the user confirms (decision 0021). A 2026-07-28 client that can show a
  # form gets an input_required result (elicitation/create) and confirms by retrying; any other
  # client gets a preview with a single-use, encrypted confirmation value to pass back in a second
  # call. Either way the confirmation names this token, event and target, and expires.
  class ReplayWebhook < Tool
    CONFIRMATION_TTL = 10.minutes
    TARGETS = %w[destination url tunnel].freeze

    tool_name "replay_webhook"
    title "Replay a webhook"
    description <<~TEXT.squish
      Sends a captured webhook again, unchanged: to one of its endpoint's destinations, to a public URL, or to your machine through your
      open `whq listen` tunnel (localhost). It asks the user to confirm first and sends nothing without that: show them the preview,
      and only call again with the confirmation once they agree. The result shows up
      in the webhook's deliveries (inspect_webhook).
    TEXT
    input_schema(
      properties: {
        id: { type: "string", description: "The webhook's id or short id." },
        target: { type: "string", enum: TARGETS, description: "destination, url, or tunnel (your open whq listen)." },
        destination_id: { type: "string", description: "Which destination, when the endpoint has more than one (ids are in inspect_webhook's deliveries)." },
        url: { type: "string", description: "The public URL to send it to, for target url." },
        confirmation: { type: "string", description: "The confirmation value from the preview, once the user agreed to send it." }
      },
      required: %w[id target], additionalProperties: false
    )
    annotations(title: "Replay a webhook", read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: true)

    class << self
      def run(scope:, call:, server_context:, id:, target:, destination_id: nil, url: nil, confirmation: nil, **)
        event = scope.find_event(id)
        endpoint = event.endpoint
        call.ids.merge!(event_id: event.id, endpoint_id: endpoint.id)

        plan = target_plan(scope, endpoint, target, destination_id, url)
        return refuse(call, "invalid_target", plan) if plan.is_a?(String)

        edit = EditedRequest.from(event).tap { |request| request.assign_attributes(target:, destination_id: plan[:destination]&.id, url:) }
        return refuse(call, "invalid_target", edit.errors.full_messages.to_sentence) unless edit.valid?

        call.ids[:destination_id] = plan[:destination].id if plan[:destination]
        state = { "token" => scope.token.id, "event" => event.id, "target" => target, "destination" => plan[:destination]&.id, "url" => url }
        confirmed = confirmed?(server_context, state, confirmation)
        return confirmed if confirmed.is_a?(MCP::Tool::Response)
        return ask(server_context, event, edit, plan, state) unless confirmed

        Replay.send!(event:, edit:, destination: plan[:destination], tunnel: plan[:tunnel])
        answer(sent: true, to: plan[:label], message: "Sending it now. The result appears in the webhook's deliveries: call inspect_webhook with #{event.short_id}.")
      end

      private

      # Internal: Picks the destination or tunnel, or says why the target can't be used.
      #
      # Returns a Hash with :label and :destination or :tunnel, or a String refusal.
      def target_plan(scope, endpoint, target, destination_id, url)
        case target
        when "destination"
          destinations = endpoint.destinations.order(:created_at).to_a
          destination = destination_id ? destinations.find { |candidate| candidate.id == destination_id } : (destinations.first if destinations.one?)
          return { destination:, label: destination.label } if destination
          return "This endpoint has no destinations: use target url or tunnel." if destinations.empty?

          "Pick a destination with destination_id: #{destinations.map { |candidate| "#{candidate.id} (#{candidate.label})" }.join(", ")}."
        when "url"
          url.present? ? { label: url.strip } : "Give the url to send it to."
        when "tunnel"
          tunnel = scope.user && Tunnel.open.find_by(endpoint:, user: scope.user)
          tunnel ? { tunnel:, label: tunnel.label } : "No whq listen tunnel of yours is open on this endpoint: run whq listen #{endpoint.slug} first."
        else
          "target must be destination, url or tunnel."
        end
      end

      # Internal: Reads the user's answer, from a form (input_required retry) or a confirmation value.
      #
      # Returns true when confirmed, nil when not asked yet, or an MCP::Tool::Response saying why
      #   nothing was sent (declined, expired, used, or for another replay).
      def confirmed?(server_context, state, confirmation)
        if (reply = server_context.input_response("confirm"))
          accepted = reply[:action].to_s == "accept" && ActiveModel::Type::Boolean.new.cast(reply.dig(:content, :confirm))
          return not_sent(server_context, "declined", "Not sent: the user didn't confirm.") unless accepted

          return unseal_and_use(server_context, state, server_context.request_state)
        end
        return if confirmation.blank?

        unseal_and_use(server_context, state, confirmation)
      end

      def unseal_and_use(server_context, state, sealed)
        sealed_state = encryptor.decrypt_and_verify(sealed.to_s, purpose: :mcp_replay)
        return not_sent(server_context, "expired", "That confirmation expired or isn't valid: call replay_webhook again without it for a new one.") unless sealed_state
        return not_sent(server_context, "mismatch", "That confirmation is for another replay: call again without it.") if sealed_state.except("nonce") != state
        # Single use: one confirmation sends once, even if the client retries.
        return not_sent(server_context, "used", "That confirmation was already used: call again without it to replay once more.") unless
          Rails.cache.write("mcp:replay:#{sealed_state["nonce"]}", true, unless_exist: true, expires_in: CONFIRMATION_TTL * 2)

        true
      end

      def not_sent(server_context, reason, message) = refuse(server_context[:call], reason, message)

      # Internal: Asks the user: an input_required form where the client can show one, else a
      # preview with the confirmation value.
      def ask(server_context, event, edit, plan, state)
        server_context[:call].outcome = "asked"
        sealed = encryptor.encrypt_and_sign(state.merge("nonce" => SecureRandom.uuid), purpose: :mcp_replay, expires_in: CONFIRMATION_TTL)
        preview = { method: edit.http_method, path: "/#{event.path}", to: plan[:label], body_size: event.body_size, webhook: event.short_id }
        message = "Send webhook #{event.short_id} (#{preview[:method]} #{preview[:path]}, #{preview[:body_size]} bytes) again to #{preview[:to]}?"
        return form(message, sealed) if form_capable?(server_context)

        answer(sent: false, preview:, confirmation: sealed,
               message: "#{message} Nothing was sent. Show the user this preview; only if they agree, call replay_webhook again with the same " \
                        "arguments and this confirmation (valid #{CONFIRMATION_TTL.in_minutes.to_i} minutes, once).")
      end

      def form(message, sealed)
        MCP::Server::InputRequiredResult.new(
          input_requests: {
            confirm: { method: "elicitation/create",
                       params: { mode: "form", message:,
                                 requestedSchema: { type: "object", required: [ "confirm" ],
                                                    properties: { confirm: { type: "boolean", title: "Send it", description: "Send this webhook again now." } } } } }
          },
          request_state: sealed
        )
      end

      # Internal: Tells whether the client takes input_required forms: a 2026-07-28 request that
      # declares elicitation (form mode, the default when no mode is named).
      def form_capable?(server_context)
        return false unless server_context.modern?

        elicitation = server_context.client_capabilities.to_h.with_indifferent_access[:elicitation]
        elicitation.is_a?(Hash) && (elicitation.except(:url).empty? || elicitation.key?(:form))
      end

      def encryptor
        ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key("mcp replay confirmation", 32))
      end
    end
  end
end
