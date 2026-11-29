# Default form builder: text fields and selects render as Ant Design components (mounted with
# turbo-mount) next to a Rails hidden field with the field's name and value. The form submits
# the hidden field; the component has no name, and its Stimulus controller
# (lib/form_field_controller.js) copies every change into the hidden field.
#
#   <%= form_with model: @user do |f| %>
#     <%= f.label :email %>
#     <%= f.email_field :email, autocomplete: "email" %>
#   <% end %>
class ApplicationFormBuilder < ActionView::Helpers::FormBuilder
  INPUT_TYPES = {
    text_field: "text",
    email_field: "email",
    url_field: "url",
    search_field: "search",
    telephone_field: "tel",
    number_field: "number"
  }.freeze

  # HTML attribute names that React spells differently.
  REACT_PROP_NAMES = {
    autocomplete: :autoComplete,
    autofocus: :autoFocus,
    maxlength: :maxLength,
    minlength: :minLength,
    readonly: :readOnly,
    inputmode: :inputMode,
    spellcheck: :spellCheck
  }.freeze

  # Rails-only options that aren't element attributes. `name` replaces the hidden field's name,
  # for repeated fields like destination[header_pairs][][name].
  RAILS_OPTIONS = %i[value include_hidden skip_default_ids name].freeze

  INPUT_TYPES.each do |helper, type|
    define_method(helper) do |method, options = {}|
      mount("Input", method, options, value_for(method, options), type:)
    end
  end

  # Public: Renders an Ant Design password field. The password is never sent back to the
  # browser: the hidden field starts empty.
  #
  # method  - The Symbol attribute name.
  # options - The Hash of element attributes, as for Rails' password_field (default: {}).
  #
  # Returns the field's HTML as an ActiveSupport::SafeBuffer.
  def password_field(method, options = {})
    mount("Password", method, options, nil)
  end

  def text_area(method, options = {})
    mount("TextArea", method, options, value_for(method, options))
  end
  alias_method :textarea, :text_area

  # Public: Renders an Ant Design select. A nil value becomes "", so a blank option shows as
  # selected.
  #
  # method       - The Symbol attribute name.
  # choices      - An Array of [label, value] pairs or plain values (default: nil).
  # options      - The Hash of Rails options; :selected overrides the attribute's value
  #                (default: {}).
  # html_options - The Hash of element attributes (default: {}).
  #
  # Examples
  #
  #   f.select :role, [["Admin", "admin"], ["Member", "member"]]
  #
  # Returns the field's HTML as an ActiveSupport::SafeBuffer.
  def select(method, choices = nil, options = {}, html_options = {})
    list = Array(choices).map { |choice| choice.is_a?(Array) ? choice : [ choice, choice ] }
    # nil becomes "", so a blank option ("Each organization's time zone") shows as selected.
    value = options.fetch(:selected) { value_for(method, options) }.to_s
    mount("Select", method, html_options, value, options: list.map { |label, val| { label:, value: val.to_s } })
  end

  private

  # <div data-controller="turbo-mount-input" data-turbo-mount-input-props-value="{...}">
  #   <input type="hidden" name="user[email]" value="..." data-turbo-mount-input-target="field">
  #   <div data-turbo-mount-input-target="mount"></div>   ← the Ant Design component renders here
  # </div>
  def mount(component, method, options, value, **extra_props)
    props = react_props(options).merge(extra_props, defaultValue: value, id: options[:id] || field_id(method))
    props[:status] = "error" if errors_on?(method)
    identifier = "turbo-mount-#{component.underscore.dasherize}"

    @template.turbo_mount(component, props: props.compact, class: "wh-field-mount") do
      @template.hidden_field_tag(options[:name] || field_name(method), value, id: nil, data: { "#{identifier}-target": "field" }) +
        @template.tag.div(data: { "#{identifier}-target": "mount" })
    end
  end

  def react_props(options)
    options.except(:class, *RAILS_OPTIONS).to_h do |key, value|
      [ REACT_PROP_NAMES.fetch(key.to_sym, key.to_sym), value ]
    end
  end

  def value_for(method, options)
    return options[:value] if options.key?(:value)

    object.public_send(method) if object.respond_to?(method)
  end

  def errors_on?(method)
    object.respond_to?(:errors) && object.errors[method].any?
  end
end
