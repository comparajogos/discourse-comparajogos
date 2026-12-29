# frozen_string_literal: true

RSpec.describe UserAnonymizer do
  fab!(:admin)
  fab!(:user)

  it "removes the location saved on the profile" do
    user.custom_fields["geo_location"] = { lat: "-22.9", lon: "-47.1", city: "Campinas" }.to_json
    user.save_custom_fields

    described_class.make_anonymous(user, admin)

    expect(UserCustomField.exists?(user: user, name: "geo_location")).to eq(false)
  end
end
