# Reads an XML body for the event page's Pretty and Tree views. Webhook bodies are untrusted, so
# parsing is locked down:
#
# - A body with a DOCTYPE is never parsed (problem :doctype). With no DTD there are no entities
#   to expand (no billion laughs) and nothing external to fetch (no XXE); webhooks don't use
#   DTDs.
# - The parser runs strict with NONET, and without NOENT, DTDLOAD, DTDATTR or HUGE, so even a
#   DTD that slipped through could neither substitute entities, load anything nor lift
#   libxml2's size and depth limits.
# - Bodies over MAX_BYTES aren't parsed (problem :too_large).
#
# The browser builds the tree from the raw text with DOMParser, only for bodies this accepted
# (whq_body_tree_controller.js). Only for display: never log what it reads.
class XmlBody
  MAX_BYTES = 1.megabyte
  PARSE_OPTIONS = Nokogiri::XML::ParseOptions.new(Nokogiri::XML::ParseOptions::STRICT | Nokogiri::XML::ParseOptions::NONET).freeze
  # application/xml, text/xml and any +xml type (application/soap+xml, application/atom+xml).
  CONTENT_TYPE = %r{\A\s*(?:(?:application|text)/xml|[\w.-]+/[\w.-]+\+xml)\s*(?:;|\z)}i
  DECLARATION = /\A﻿?\s*(<\?xml\b[^>]*\?>)/

  # Public: Tells whether a body should be read as XML: by its content type, or, when there is
  # none, only when it starts with an XML declaration (`<?xml`), so plain text and HTML aren't
  # mistaken for it.
  #
  # content_type - The request's Content-Type String, or nil.
  # text         - The body String.
  #
  # Examples
  #
  #   XmlBody.xml?("application/soap+xml; charset=utf-8", "<Envelope/>") # => true
  #   XmlBody.xml?(nil, "<?xml version=\"1.0\"?><a/>")                    # => true
  #   XmlBody.xml?(nil, "<a/>")                                            # => false
  #
  # Returns true or false.
  def self.xml?(content_type, text)
    return content_type.match?(CONTENT_TYPE) if content_type.present?

    text.to_s.match?(DECLARATION)
  end

  attr_reader :document, :problem, :declaration, :bytesize

  # text - The body String in UTF-8.
  def initialize(text)
    @bytesize = text.bytesize
    @problem = if bytesize > MAX_BYTES then :too_large
    elsif text.include?("<!DOCTYPE") then :doctype
    end
    return if problem

    @document = Nokogiri::XML(text, nil, "UTF-8", PARSE_OPTIONS.to_i)
    @declaration = text[DECLARATION, 1]
  rescue Nokogiri::XML::SyntaxError
    @problem = :invalid
  end

  # Public: Tells whether the body parsed and can be shown pretty and as a tree.
  #
  # Returns true or false.
  def readable? = problem.nil?

  # Public: Lays the document out indented by two spaces: an element whose only content is a
  # line of text stays on one line; whitespace between elements is dropped (Raw keeps it).
  # Comments, CDATA and processing instructions are kept. Text and attribute values are
  # re-escaped, so the result is valid XML.
  #
  # Examples
  #
  #   XmlBody.new('<a id="1"><b>hi</b></a>').pretty_lines
  #   # => [[[nil, ""], [:tag, "<a"], [nil, " "], [:attr, "id"], [nil, "="], [:value, "\"1\""], [:tag, ">"]],
  #   #     [[nil, "  "], [:tag, "<b"], [:tag, ">"], [:text, "hi"], [:tag, "</b>"]],
  #   #     [[nil, ""], [:tag, "</a>"]]]
  #
  # Returns an Array of lines, each an Array of [kind, text] tokens (kind :tag, :attr, :value,
  # :text, :cdata, :comment, :declaration, or nil for spacing).
  def pretty_lines
    lines = []
    lines << [ [ :declaration, declaration ] ] if declaration
    document.children.each { |node| add_lines(node, 0, lines) }
    lines
  end

  private

  def add_lines(node, depth, lines)
    indent = [ nil, "  " * depth ]
    return lines << [ indent, *leaf(node) ] unless node.element?

    children = node.children.reject { |child| child.text? && child.content.strip.empty? }
    open = start_tag(node)
    if children.empty?
      lines << [ indent, *open, [ :tag, "/>" ] ]
    elsif children.one? && inline?(children.first)
      lines << [ indent, *open, [ :tag, ">" ], *leaf(children.first), [ :tag, "</#{qualified_name(node)}>" ] ]
    else
      lines << [ indent, *open, [ :tag, ">" ] ]
      children.each { |child| add_lines(child, depth + 1, lines) }
      lines << [ indent, [ :tag, "</#{qualified_name(node)}>" ] ]
    end
  end

  def start_tag(node)
    tokens = [ [ :tag, "<#{qualified_name(node)}" ] ]
    node.namespace_definitions.each do |namespace|
      tokens.push([ nil, " " ], [ :attr, [ "xmlns", namespace.prefix ].compact.join(":") ], [ nil, "=" ], [ :value, namespace.href.encode(xml: :attr) ])
    end
    node.attribute_nodes.each do |attribute|
      tokens.push([ nil, " " ], [ :attr, qualified_name(attribute) ], [ nil, "=" ], [ :value, attribute.value.encode(xml: :attr) ])
    end
    tokens
  end

  def inline?(node) = (node.text? || node.cdata?) && !node.content.strip.include?("\n")

  def leaf(node)
    if node.cdata? then [ [ :cdata, "<![CDATA[#{node.content}]]>" ] ]
    elsif node.text? then [ [ :text, node.content.strip.encode(xml: :text) ] ]
    elsif node.comment? then [ [ :comment, "<!--#{node.content}-->" ] ]
    elsif node.processing_instruction? then [ [ :comment, "<?#{node.name} #{node.content}?>" ] ]
    else [ [ :text, node.to_s ] ]
    end
  end

  def qualified_name(node) = [ node.namespace&.prefix, node.name ].compact.join(":")
end
