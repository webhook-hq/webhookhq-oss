require "rails_helper"

RSpec.describe XmlBody do
  # Ten levels of ten: about 3 GB of "lol" if the parser expanded it.
  let(:billion_laughs) do
    entities = (1..9).map { |level| %(<!ENTITY lol#{level} "#{"&lol#{level - 1};" * 10}">) }.join
    %(<?xml version="1.0"?><!DOCTYPE lolz [<!ENTITY lol0 "lol">#{entities}]><lolz>&lol9;</lolz>)
  end
  let(:secret_file) { Tempfile.new("xxe").tap { |file| file.write("TOP-SECRET-MARKER") && file.flush } }
  let(:xxe) { %(<?xml version="1.0"?><!DOCTYPE r [<!ENTITY xxe SYSTEM "file://#{secret_file.path}">]><r>&xxe;</r>) }

  def pretty(text) = described_class.new(text).pretty_lines.map { |line| line.map(&:last).join }

  describe ".xml?" do
    it "reads XML content types, with parameters and in any case" do
      types = [ "application/xml", "text/xml; charset=utf-8", "application/soap+xml", "Application/Atom+XML", "application/vnd.foo+xml;v=2" ]

      expect(types.map { |type| described_class.xml?(type, "<a/>") }).to all(be true)
    end

    it "leaves other content types alone, whatever the body looks like" do
      types = [ "application/json", "text/plain", "text/html", "application/xml-dtd", "application/x-www-form-urlencoded" ]

      expect(types.map { |type| described_class.xml?(type, "<?xml version=\"1.0\"?><a/>") }).to all(be false)
    end

    it "sniffs a body without a content type only by its XML declaration" do
      expect([ described_class.xml?(nil, "\n <?xml version=\"1.0\"?><a/>"), described_class.xml?("", "<a/>"), described_class.xml?(nil, "<html></html>") ])
        .to eq [ true, false, false ]
    end
  end

  describe "#pretty_lines" do
    let(:soap) do
      %(<?xml version="1.0" encoding="UTF-8"?><soap:Envelope xmlns:soap="urn:soap"><soap:Body id="a &amp; &quot;b&quot;">) +
        %(<Status>delivered &lt;ok&gt;</Status><Empty/></soap:Body></soap:Envelope>)
    end

    it "indents elements, keeps one-line text inline and re-escapes text and attributes" do
      expect(pretty(soap)).to eq [ %(<?xml version="1.0" encoding="UTF-8"?>), %(<soap:Envelope xmlns:soap="urn:soap">),
                                   %(  <soap:Body id="a &amp; &quot;b&quot;">), %(    <Status>delivered &lt;ok&gt;</Status>),
                                   %(    <Empty/>), %(  </soap:Body>), %(</soap:Envelope>) ]
    end

    it "keeps comments, CDATA and processing instructions, and drops whitespace between elements" do
      expect(pretty(%(<!-- note --><a>\n  <?pi go?>\n  <b><![CDATA[<raw>]]></b>\n</a>))).to eq [
        "<!-- note -->", "<a>", "  <?pi go?>", "  <b><![CDATA[<raw>]]></b>", "</a>"
      ]
    end
  end

  describe "what it won't read" do
    it "refuses bodies that aren't well-formed XML" do
      expect([ described_class.new("<a><b></a>").problem, described_class.new("<a/><b/>").problem ]).to eq [ :invalid, :invalid ]
    end

    # Counts calls to the parser.
    def parses
      count = 0
      allow(Nokogiri).to receive(:XML) { count += 1 }
      yield
      count
    end

    it "refuses bodies over MAX_BYTES without parsing them" do
      xml = nil
      parsed = parses { xml = described_class.new("<a>#{"x" * XmlBody::MAX_BYTES}</a>") }

      expect([ xml.problem, parsed ]).to eq [ :too_large, 0 ]
    end

    it "refuses a billion-laughs body without parsing it" do
      xml = nil
      parsed = parses { xml = described_class.new(billion_laughs) }

      expect([ xml.problem, xml.readable?, xml.document, parsed ]).to eq [ :doctype, false, nil, 0 ]
    end

    it "refuses an external entity body without parsing it" do
      xml = nil
      parsed = parses { xml = described_class.new(xxe) }

      expect([ xml.problem, parsed ]).to eq [ :doctype, 0 ]
    end
  end

  # Defence in depth: the parse options alone would stop both attacks if a DTD ever got through.
  describe "PARSE_OPTIONS" do
    def parse(text) = Nokogiri::XML(text, nil, "UTF-8", XmlBody::PARSE_OPTIONS.to_i)

    it "is strict, without network, entity substitution, DTD loading or huge documents" do
      options = XmlBody::PARSE_OPTIONS

      expect([ options.strict?, options.nonet?, options.noent?, options.dtdload?, options.dtdattr?, options.huge? ]).to eq [ true, true, false, false, false, false ]
    end

    it "never reads a file an external entity points at" do
      expect(parse(xxe).to_s).not_to include("TOP-SECRET-MARKER")
    end

    it "never expands a billion-laughs body" do
      expect { parse(billion_laughs) }.to raise_error(Nokogiri::XML::SyntaxError, /amplification/)
    end
  end
end
