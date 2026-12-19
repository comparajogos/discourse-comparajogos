# frozen_string_literal: true

RSpec.describe "Compara push notifications" do
  fab!(:user) { Fabricate(:user, last_seen_at: 40.days.ago) }

  before do
    SiteSetting.content_localization_enabled = true
    Fabricate(:bound_push_subscription, user: user)
    Jobs.run_immediately!
  end

  def notify(type, **data)
    Notification.create!(
      user: user,
      notification_type: Notification.types[type],
      data: {
        title: "Nova venda!",
        message: "Pedido #7: Azul",
        link: "/my-sales/7",
        key: "abc",
        **data,
      }.to_json,
    )
  end

  it "sends orders, auctions and trades with a link outside the forum" do
    sent = nil
    WebPush.stubs(:payload_send).with { |args| sent = JSON.parse(args[:message]) }
    set_subfolder "/f"

    notify(:compara_activity)

    expect(sent).to include(
      "title" => "Nova venda!",
      "body" => "Pedido #7: Azul",
      "tag" => "compara-abc",
      "action_data" => {
        "icon" => SiteIconManager.apple_touch_icon_url,
      },
    )
    expect(sent["base_url"] + sent["url"]).to end_with("/f/../my-sales/7")
  end

  it "sends the price alerts marked for push" do
    WebPush.expects(:payload_send).once
    notify(:compara_alert, push: true)
  end

  it "does not send other price alerts, nor anything when the plugin is disabled" do
    WebPush.expects(:payload_send).never
    notify(:compara_alert)
    SiteSetting.comparajogos_enabled = false
    notify(:compara_alert, push: true)
    notify(:compara_activity)
  end
end
