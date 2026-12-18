# frozen_string_literal: true

# name: discourse-compara-notifications
# about: Registers the notification types that Compara Jogos creates through the core notifications API
# version: 0.1
# authors: Compara Jogos
# url: https://www.comparajogos.com.br

enabled_site_setting :compara_notifications_enabled

module ::ComparaNotifications
  TYPES = { compara_alert: 1100, compara_activity: 1101 }.freeze
end

after_initialize do
  reloadable_patch do
    ComparaNotifications::TYPES.each { |name, id| Notification.types[name] ||= id }
  end

  # An unread notification is replaced by a newer one carrying the same key.
  ComparaNotifications::TYPES.each_value do |type|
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
end
