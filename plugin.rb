# frozen_string_literal: true

# name: discourse-comparajogos
# about: Registers the notification types that Compara Jogos creates through the notifications API and sends orders, auctions, trades and requested price alerts as push.
# version: 0.0.1
# authors: Compara Jogos
# url: https://github.com/comparajogos/discourse-comparajogos

enabled_site_setting :comparajogos_enabled
register_service_worker "service-worker/compara-push.js"

module ::Comparajogos
  # Stored in the database: never change these numbers.
  NOTIFICATION_TYPES = { compara_alert: 1100, compara_activity: 1101 }.freeze
end

after_initialize do
  reloadable_patch { Notification.types.merge!(Comparajogos::NOTIFICATION_TYPES) }

  # The Locations plugin only removes anonymized members from its map.
  on(:user_anonymized) do |args|
    UserCustomField.where(user_id: args[:user].id, name: "geo_location").delete_all
  end

  # A new notification replaces the unread one that has the same key.
  Comparajogos::NOTIFICATION_TYPES.each_value do |type|
    register_notification_consolidation_plan(
      Notifications::DeletePreviousNotifications.new(
        type: type,
        previous_query_blk:
          proc do |notifications, data|
            notifications.where(read: false).where("data::json ->> 'key' = ?", data[:key].to_s)
          end,
      ).set_precondition(precondition_blk: proc { |data| data[:key].present? }),
    )
  end

  # Replies, messages and chat show who wrote them.
  on(:push_notification) do |user, payload|
    sender = User.find_by_username(payload[:username]) if payload[:username]
    # Event reminders name the member who receives them.
    next if sender.nil? || sender == user

    image = UrlHelper.absolute(sender.avatar_template.gsub("{size}", "144"))
    payload[:action_data] = { **payload[:action_data].to_h, image: }
  end

  on(:notification_created) do |notification|
    type = notification.notification_type
    next unless Comparajogos::NOTIFICATION_TYPES.value?(type)

    data = notification.data_hash
    next if type == Comparajogos::NOTIFICATION_TYPES[:compara_alert] && !data[:push]

    user = notification.user
    next if user.do_not_disturb?

    # A member who first subscribes while the job is queued would receive an older alert.
    unless user.push_subscriptions.with_unexpired_login.exists? ||
             UserApiKey.push_clients_for(user).any?
      next
    end

    # PostAlerter delays pushes for active members and applies forum-only filters.
    Jobs.enqueue(
      :deliver_push_notification,
      user_id: user.id,
      bypass_time_window: true,
      payload: {
        notification_type: type,
        translated_title: data[:title],
        excerpt: data[:message],
        # Compara pages live outside the forum's subfolder.
        post_url: "/..#{data[:link]}",
        tag: "compara-#{data[:key] || notification.id}",
        # Core only has push icons for its own types.
        action_data: { icon: SiteIconManager.apple_touch_icon_url, image: data[:image] }.compact,
      },
    )
  end
end
