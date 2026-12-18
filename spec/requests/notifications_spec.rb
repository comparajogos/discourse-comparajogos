# frozen_string_literal: true

RSpec.describe NotificationsController do
  fab!(:admin)
  fab!(:user) { Fabricate(:user, last_seen_at: 1.minute.ago) }

  before { SiteSetting.comparajogos_enabled = true }

  def create_notification(type, data = {})
    post "/notifications.json",
         params: {
           notification_type: Notification.types[type],
           user_id: user.id,
           data: {
             title: "Pedido enviado",
             link: "https://www.comparajogos.com.br/my-orders/1",
           }.merge(data).to_json,
         }
  end

  it "exposes the types to the forum frontend" do
    get "/site.json"
    expect(response.parsed_body["notification_types"]).to include(
      "compara_alert" => 1100,
      "compara_activity" => 1101,
    )
  end

  it "lets only admins create them" do
    sign_in(user)
    create_notification(:compara_activity)
    expect(response.status).to eq(403)
  end

  it "creates them through the core admin endpoint without email, with a live count update" do
    sign_in(admin)
    Jobs.run_immediately!

    messages = nil
    expect {
      messages =
        MessageBus.track_publish("/notification/#{user.id}") do
          create_notification(:compara_activity)
        end
    }.not_to change { ActionMailer::Base.deliveries.size }

    expect(response.status).to eq(200)
    expect(messages.size).to eq(1)
    expect(Notification.last.data_hash[:title]).to eq("Pedido enviado")
  end

  it "filters, dismisses and deletes by type" do
    sign_in(admin)
    create_notification(:compara_activity)
    create_notification(:compara_alert, title: "R$ 90")
    alert_id = response.parsed_body["id"]

    sign_in(user)
    get "/notifications.json", params: { filter_by_types: "compara_activity" }
    expect(response.parsed_body["notifications"].map { |n| n["notification_type"] }).to eq([1101])

    put "/notifications/mark-read.json", params: { dismiss_types: "compara_alert" }
    expect(Notification.where(user: user, read: false).pluck(:notification_type)).to eq([1101])

    get "/session/current.json"
    expect(response.parsed_body["current_user"]["grouped_unread_notifications"]).to eq("1101" => 1)

    delete "/notifications/#{alert_id}.json"
    expect(response.status).to eq(403)

    sign_in(admin)
    delete "/notifications/#{alert_id}.json"
    expect(response.status).to eq(200)
    expect(Notification.where(user: user).count).to eq(1)
  end

  describe "notifications sharing a key" do
    fab!(:other_user, :user)

    before { sign_in(admin) }

    def titles
      Notification.where(user: user).order(:id).map { |n| n.data_hash[:title] }
    end

    it "replaces the unread one and keeps the others" do
      Notification.create!(
        user: other_user,
        notification_type: 1100,
        data: { title: "other user", key: "product-7" }.to_json,
      )
      create_notification(:compara_activity, title: "other type", key: "product-7")
      create_notification(:compara_alert, title: "other product", key: "product-8")
      create_notification(:compara_alert, title: "R$ 100", key: "product-7")
      create_notification(:compara_alert, title: "R$ 90", key: "product-7")

      expect(response.status).to eq(200)
      expect(titles).to eq(["other type", "other product", "R$ 90"])
      expect(Notification.where(user: other_user).count).to eq(1)
    end

    it "keeps the previous one once it was read" do
      create_notification(:compara_alert, title: "R$ 100", key: "product-7")
      Notification.where(user: user).update_all(read: true)
      create_notification(:compara_alert, title: "R$ 90", key: "product-7")
      expect(titles).to eq(["R$ 100", "R$ 90"])
    end

    it "never replaces without a key" do
      2.times { create_notification(:compara_activity) }
      expect(titles.size).to eq(2)
    end
  end
end
