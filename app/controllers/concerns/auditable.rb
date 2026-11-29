# Audit lines for every action of the controllers that include it (ApplicationController and the
# API), with the action-audit gem: each action's message comes from
# config/audit.yml (a spec checks every route has one) and is logged as a line tagged AUDIT, in
# Rails' text format with key=value ids (config/initializers/action_audit.rb), failures included.
# What changed in the data is recorded separately by paper_trail (Versioned, AuditVersion).
#
# Messages interpolate only the URL's own parameters, slugs and what the action passes to `audit`,
# never the request body, so passwords, secrets and payloads can't end up in an audit line. People
# and things are named by id (audit_ids), never by email, name or a label someone typed.
module Auditable
  extend ActiveSupport::Concern
  include ActionAudit

  included do
    before_action :set_paper_trail_whodunnit # paper_trail's, using user_for_paper_trail below
  end

  private

  # Internal: Adds values for this action's message. Keys ending in _id are also logged as
  # key=value after the message.
  #
  # values - The Hash of message keys to values.
  #
  # Examples
  #
  #   audit(role: "admin")
  #   audit(token_id: token.id)
  #
  # Returns the Hash of every value given so far.
  def audit(**values) = audit_values.merge!(values.transform_values(&:to_s))

  # Internal: Holds the values this action passed to audit.
  #
  # Returns the Hash of String keys to String values.
  def audit_values = @audit_values ||= {}

  # Internal: Writes the action's audit line (the gem's after_action), with its outcome and ids.
  #
  # Returns nothing.
  def audit_request
    Current.set(audit_outcome: audit_succeeded? ? "succeeded" : "failed", audit_ids:) { super }
  end

  # Internal: Fills in the action's message. The gem passes the request's params; the URL's
  # parameters, audit_defaults and the values passed to audit are used instead, so nothing from
  # the request body can appear.
  #
  # message - The String message from config/audit.yml.
  # _params - The request's params (ignored).
  #
  # Raises ArgumentError outside production when a successful action left a value out.
  #
  # Returns the String message.
  def interpolate_message(message, _params)
    values = request.path_parameters.except(:controller, :action, :format, :subdomain, :domain).transform_values(&:to_s)
    values = values.merge(audit_defaults).merge(audit_values)
    missing = message.to_s.scan(/%\{(\w+)\}/).flatten.map(&:to_sym) - values.keys
    if missing.any?
      # Refused requests often stop before the action knows its values; a success never should.
      raise ArgumentError, "#{controller_path}##{action_name} didn't audit #{missing.to_sentence}" if Current.audit_outcome == "succeeded" && !Rails.env.production?

      missing.each { |key| values[key] = "?" }
    end
    super(message, ActionController::Parameters.new(values))
  end

  # Internal: Lists the slugs and short ids of what the controller loaded, under the names
  # config/audit.yml uses. Never names: an organization, workspace or endpoint name is something
  # a person typed.
  #
  # Returns the Hash of Symbol keys to String values.
  def audit_defaults
    { organization: Current.organization&.slug, workspace: (Current.workspace || @workspace)&.slug,
      endpoint: @endpoint&.slug, event: @event&.short_id, role: (@invitation || @membership)&.role }.compact.transform_values(&:to_s)
  end

  # Internal: Lists the ids logged after the message (CLAUDE.md, Logging): what the controller
  # loaded, and the _id values the action passed to audit. member_id is the member's user id.
  #
  # Returns the Hash of Symbol keys to ids.
  def audit_ids
    { endpoint_id: @endpoint&.id, destination_id: @destination&.id, event_id: @event&.id, invitation_id: @invitation&.id,
      member_id: (@membership.user_id if @membership.is_a?(Membership)) }
      .merge(audit_values.select { |key, _| key.end_with?("_id") }.symbolize_keys).compact_blank
  end

  # Internal: Tells whether the action did what it was asked. Refused and invalid requests
  # render 4xx or redirect with an alert: nothing changed.
  #
  # Returns true or false.
  def audit_succeeded?
    response.status < 400 && !(respond_to?(:flash, true) && flash[:alert].present?)
  end

  # Internal: Tells paper_trail who made a change (AuditVersion#whodunnit). paper_trail asks
  # before authentication has run, so it gets a proc it calls when it saves a version.
  #
  # Returns a Proc returning the String actor key.
  def user_for_paper_trail = -> { AuditVersion.actor_key }

  # Internal: Tells paper_trail where a change came from.
  #
  # Returns the Hash of the IP address and request id.
  def info_for_paper_trail = { ip_address: request.remote_ip, request_id: request.request_id }
end
