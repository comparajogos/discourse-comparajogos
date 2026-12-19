# frozen_string_literal: true

# Core already skips the per IP limits for API keys. Compara sends bursts from
# one address and depends on it.
RSpec.describe "Rate limits for Compara's API calls" do
  fab!(:user)
  let!(:api_key) { Fabricate(:api_key, user: Fabricate(:admin)) }

  before do
    RateLimiter.enable
    global_setting :max_reqs_per_ip_mode, "block"
    global_setting :max_reqs_per_ip_per_10_seconds, 3
    global_setting :max_admin_api_reqs_per_minute, 8
  end

  def statuses(headers, ip:)
    Array.new(10) do
      post "/notifications.json",
           params: {
             notification_type: Comparajogos::NOTIFICATION_TYPES[:compara_alert],
             user_id: user.id,
             data: "{}",
           },
           headers:,
           env: {
             "REMOTE_ADDR" => ip,
           }
      response.status
    end
  end

  it "applies only the admin API limit to a valid key" do
    expect(statuses({ "Api-Key" => api_key.key }, ip: "1.2.3.4")).to eq([200] * 8 + [429] * 2)
  end

  it "applies the per IP limit to an invalid key" do
    expect(statuses({ "Api-Key" => "invalid" }, ip: "1.2.3.5")).to eq([403] * 3 + [429] * 7)
  end

  it "applies the per IP limit to a revoked key" do
    key = api_key.key
    api_key.update!(revoked_at: Time.zone.now)

    expect(statuses({ "Api-Key" => key }, ip: "1.2.3.6")).to eq([403] * 3 + [429] * 7)
  end

  it "applies the per IP limit without a key" do
    expect(statuses({}, ip: "1.2.3.7")).to eq([403] * 3 + [429] * 7)
  end
end
