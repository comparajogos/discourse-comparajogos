# **Compara Jogos** Plugin

**Registers the `compara_alert` and `compara_activity` notification types**

[Compara Jogos](https://www.comparajogos.com.br) creates these notifications with `POST /notifications.json`. If `data` has a `key`, the new notification replaces the unread one of the same type and key.

New `compara_activity` notifications (orders, auctions and trades), and `compara_alert` ones with `push` in `data`, are also sent as push to members who enabled it in the forum.
