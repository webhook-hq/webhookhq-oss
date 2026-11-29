require "rails_helper"

RSpec.describe FormFields do
  def pairs(body, content_type = "application/x-www-form-urlencoded")
    described_class.parse(body, content_type).fields.map { |field| [ field.name, field.value ] }
  end

  describe "url-encoded bodies" do
    it "reads Twilio's status callback as names and values" do
      expect(pairs("MessageStatus=delivered&MessageSid=SM8f2a&To=%2B15558675309")).to eq [
        [ "MessageStatus", "delivered" ], [ "MessageSid", "SM8f2a" ], [ "To", "+15558675309" ]
      ]
    end

    it "keeps repeated keys and nested names as sent, in order" do
      body = "tags%5B%5D=a&customer[address][city]=Pune&tags%5B%5D=b"

      expect(pairs(body)).to eq [ [ "tags[]", "a" ], [ "customer[address][city]", "Pune" ], [ "tags[]", "b" ] ]
    end

    it "decodes plus signs and UTF-8, and reads names without a value as empty" do
      expect(pairs("note=caf%C3%A9+au+lait&flag&&")).to eq [ [ "note", "café au lait" ], [ "flag", "" ] ]
    end

    it "keeps text that isn't valid percent-encoding or UTF-8 as sent" do
      expect(pairs("a=100%25&b=%ZZ&c=%FF")).to eq [ [ "a", "100%" ], [ "b", "%ZZ" ], [ "c", "%FF" ] ]
    end

    it "matches the content type with a charset, in any case" do
      expect(pairs("a=1", "Application/X-WWW-Form-Urlencoded; charset=UTF-8")).to eq [ [ "a", "1" ] ]
    end

    it "lists at most LIMIT fields and counts the rest" do
      form = described_class.parse(Array.new(FormFields::LIMIT + 5) { |i| "f#{i}=x" }.join("&"), "application/x-www-form-urlencoded")

      expect([ form.fields.size, form.count, form.truncated? ]).to eq [ FormFields::LIMIT, FormFields::LIMIT + 5, true ]
    end
  end

  describe "multipart bodies" do
    let(:body) do
      [ "--XyZ", %(Content-Disposition: form-data; name="note"), "", "two\r\nlines",
        "--XyZ", %(Content-Disposition: form-data; name="photo"; filename="cat.png"), "Content-Type: image/png", "", "\x89PNG\x00".b,
        "--XyZ", %(Content-Disposition: form-data; name="blob"), "", "\xFF\xFE".b,
        "--XyZ--", "" ].map(&:b).join("\r\n")
    end
    let(:form) { described_class.parse(body, %(multipart/form-data; boundary="XyZ")) }

    it "reads text parts' values, and uploads and binary parts by size" do
      expect(form.fields.map { |field| [ field.name, field.value, field.filename, field.size ] }).to eq [
        [ "note", "two\r\nlines", nil, 10 ], [ "photo", nil, "cat.png", 5 ], [ "blob", nil, nil, 2 ]
      ]
    end

    it "reads nothing without a boundary" do
      expect(described_class.parse(body, "multipart/form-data")).to be_nil
    end
  end

  it "reads nothing from other content types or empty bodies" do
    expect([ described_class.parse("a=1", "application/json"), described_class.parse("", "application/x-www-form-urlencoded") ]).to eq [ nil, nil ]
  end
end
