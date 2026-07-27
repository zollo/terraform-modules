# ---------------------------------------------------------------------------
# Optional Action Group
#
# The source ARM template only *consumed* an action group id. This module can
# additionally create a basic email action group and wire it into every alert
# rule (alongside any pre-existing action_group_ids), so a single apply gives
# you a fully-notifying alert stack. For richer receivers (PagerDuty, webhook,
# Teams, SMS) create the action group separately and pass its id in
# `action_group_ids`.
# ---------------------------------------------------------------------------

resource "azurerm_monitor_action_group" "this" {
  count               = var.create_action_group ? 1 : 0
  name                = "${var.name_prefix}-ag"
  resource_group_name = local.resource_group_name
  short_name          = var.action_group_short_name
  tags                = var.tags

  dynamic "email_receiver" {
    for_each = var.action_group_email_receivers
    content {
      name                    = email_receiver.key
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}
