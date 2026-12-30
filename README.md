# World Buff Shot - Discord uploader

Posts the screenshots taken by the World Buff Shot addon to a Discord channel. WoW addons
have no network access, so this script runs next to the game and watches its Screenshots
folders. Only screenshots carrying the addon's color marker are sent.

## Use

1. In Discord: channel settings > Integrations > Webhooks > New Webhook > Copy Webhook URL.
2. Run `Start Discord Upload.cmd` and paste the URL. It is asked for once.
3. In game: `/wbs discord`, then `/wbs test`.

Keep the window open while playing. Screenshots taken while it is closed are not sent.

The script expects WoW in `C:\Program Files (x86)\World of Warcraft`. For another folder,
run `Start Discord Upload.cmd` with `-WowPath "D:\World of Warcraft"`. Use `-Reset` to
change the webhook.

## Privacy

- `webhook.dat` holds the webhook URL, encrypted for the current Windows account. It is
  ignored by Git. Anyone who has the URL can post to the channel.
- A screenshot shows the whole screen, including visible chat.

## Tests

`tests\run.ps1` checks marker detection, uploads and the watching loop against a fake
Discord on localhost. Nothing is sent to the real one.
