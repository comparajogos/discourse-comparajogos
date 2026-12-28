# frozen_string_literal: true

RSpec.describe Comparajogos do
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

  it "sends the picture of the product" do
    sent = nil
    WebPush.stubs(:payload_send).with { |args| sent = JSON.parse(args[:message]) }

    notify(:compara_activity, image: "https://example.com/azul.jpg")

    expect(sent["action_data"]["image"]).to eq("https://example.com/azul.jpg")
  end

  it "adds the author's avatar to forum pushes and keeps their actions" do
    sent = nil
    WebPush.stubs(:payload_send).with { |args| sent = JSON.parse(args[:message]) }
    author = Fabricate(:user)

    PostAlerter.push_notification(
      user,
      {
        notification_type: Notification.types[:chat_message],
        username: author.username,
        translated_title: "Azul",
        action_data: {
          channel_id: 7,
        },
      },
    )

    expect(sent["action_data"]).to match("channel_id" => 7, "image" => %r{\Ahttps?://.+/144[/.]})
  end

  it "does not show members their own avatar" do
    sent = nil
    WebPush.stubs(:payload_send).with { |args| sent = JSON.parse(args[:message]) }

    PostAlerter.push_notification(
      user,
      {
        notification_type: Notification.types[:event_reminder],
        username: user.username,
        translated_title: "Azul",
      },
    )

    expect(sent["action_data"].to_h).not_to include("image")
  end

  it "sends the price alerts marked for push" do
    WebPush.expects(:payload_send).once
    notify(:compara_alert, push: true)
  end

  it "does not wait while the member is on the forum" do
    user.update!(last_seen_at: Time.zone.now)
    WebPush.expects(:payload_send).twice
    notify(:compara_activity)
    notify(:compara_alert, push: true)
  end

  it "skips the delivery job for members without a push subscription" do
    Jobs.run_later!
    user.push_subscriptions.destroy_all
    expect_not_enqueued_with(job: :deliver_push_notification) { notify(:compara_activity) }
  end

  it "does not send a price alert created before the member opted in" do
    Jobs.run_later!
    user.push_subscriptions.destroy_all
    notify(:compara_alert, push: true)

    Fabricate(:bound_push_subscription, user: user)
    WebPush.expects(:payload_send).never
    Jobs::DeliverPushNotification.drain
  end

  it "respects opt-out between creation and delivery" do
    Jobs.run_later!
    notify(:compara_activity)

    user.push_subscriptions.destroy_all
    WebPush.expects(:payload_send).never
    Jobs::DeliverPushNotification.drain
  end

  it "reaches a Hub client without a browser subscription" do
    user.push_subscriptions.destroy_all
    url = "https://hub.example.com/push"
    SiteSetting.allowed_user_api_push_urls = url
    Fabricate(
      :user_api_key,
      user: user,
      client: Fabricate(:user_api_key_client),
      push_url: url,
      scopes: [Fabricate.build(:user_api_key_scope, name: "push")],
    )
    request = stub_request(:post, url)
    WebPush.expects(:payload_send).never

    notify(:compara_alert, push: true)

    expect(request).to have_been_requested.once
  end

  it "sends nothing during do not disturb" do
    Fabricate(:do_not_disturb_timing, user: user, starts_at: 1.hour.ago, ends_at: 1.hour.from_now)
    WebPush.expects(:payload_send).never
    notify(:compara_activity)
    notify(:compara_alert, push: true)
  end

  it "still reaches members who only want forum pushes from chat" do
    plugin = Plugin::Instance.new
    DiscoursePluginRegistry.register_push_notification_filter(proc { false }, plugin)
    WebPush.expects(:payload_send).twice
    notify(:compara_activity)
    notify(:compara_alert, push: true)
  ensure
    DiscoursePluginRegistry._raw_push_notification_filters.reject! do |entry|
      entry[:plugin] == plugin
    end
  end

  it "does not send other price alerts, nor anything when the plugin is disabled" do
    WebPush.expects(:payload_send).never
    notify(:compara_alert)
    SiteSetting.comparajogos_enabled = false
    notify(:compara_alert, push: true)
    notify(:compara_activity)
  end
end
