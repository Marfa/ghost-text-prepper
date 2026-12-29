# Ghost Text Prepper

Раз в сутки чистит AI-пометки в **scheduled** постах Ghost, пишет короткие SEO/social-описания (≤146 символов) и готовит `.jpg` OG-картинки для Telegram. Для тех же scheduled без обложки генерирует cover через BotHub (`gemini-2.5-flash-image`) в `feature_image` / OG / Twitter.

```bash
python app.py
```

На выходе scheduled-пост без невидимого Unicode (ZWSP, tag chars, private use; безопасные bidi/emoji glue сохраняются) и `data-ai*`, без лишних `<u>` в ссылках — плюс готовый excerpt и `og_image` в `.jpg`. BotHub-обложка сразу как `.jpg` без текста на картинке (если задан `BOTHUB_API_KEY`).

## Что делает

| Шаг | Результат |
| --- | --- |
| [watermarks-remover](https://github.com/guillaumemeyer/watermarks-remover) Layer A | С тела и заголовка снимаются невидимые Unicode-пометки, `data-ai*` и лишние `<u>` внутри ссылок |
| HF [openai/gpt-oss-20b](https://huggingface.co/openai/gpt-oss-20b), fallback [Groq](https://console.groq.com) | При `status:scheduled` в окне: `custom_excerpt`, `meta_description`, `og_description`, `twitter_description` |
| [BotHub](https://bothub.ru/text-to-image-ai-generator) `gemini-2.5-flash-image` | При `status:scheduled` в окне и пустом `feature_image`: обложка как `.jpg` в `feature_image` / `og_image` / `twitter_image` |
| Telegram OG | PNG-обложка → реальный `.jpg` в `og_image` / `twitter_image` (WebpageBot не любит JPEG под `.png` URL) |

Нужен `HF_TOKEN` и/или `GROQ_API_KEY`. При 402 (credits HF) остаток прогона идёт через Groq. Текст поста не переписывается (Layer B / paraphrase выключен: это ломает тон). C2PA не трогается. Обложки — только если задан `BOTHUB_API_KEY`; посты с уже заполненным `feature_image` пропускаются (`SKIP_COVER_COMPLETE=1`).

## Запуск

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
python app.py --self-check
python app.py
```

Только OG-фикс по всем scheduled и published с PNG:

```bash
python app.py --fix-telegram-og
```

Один пост (scrub + excerpt + cover + Telegram OG) — локально или Actions **Prep one post**:

```bash
python app.py --prep-post https://blog.themarfa.name/nakrutka-laikov-v-tvittere-na-zelenka-work/
# или Admin #/editor/post/<id> / slug / preview /p/<uuid>/ / Ghost id
```

Только Telegram OG по slug:

```bash
python app.py --fix-telegram-og-slug kak-besplatno-nastroit-sinkhronizatsiiu-obsidian-s-pomoshchiu-livesync
```

## Telegram / WebpageBot

Telegram кэширует превью в момент **первого** запроса. Отложенное сообщение боту со ссылкой на ещё не опубликованный пост в момент отправки часто застаёт PNG-обложку → пустой кэш. `@WebpageBot` потом пишет success, но карточку не показывает; помогает `?v=1` в Saved Messages.

Автофиксы:

| Что | Когда |
| --- | --- |
| Daily prep | scheduled + published в окне `lastRunAt` |
| Actions cron `*/30` | посты, обновлённые за последние 2 часа |
| Cloudflare Worker (рекомендуется) | сразу на `post.published` / `post.scheduled` / `post.edited` |

### Worker (мгновенно при публикации)

```bash
cd cloudflare-worker
npx wrangler secret put GHOST_URL          # https://blog.themarfa.name
npx wrangler secret put GHOST_ADMIN_API_KEY
npx wrangler deploy
WEBHOOK_TARGET_URL=https://ghost-telegram-og-webhook.<you>.workers.dev/ \
  python scripts/register-telegram-og-webhooks.py
```

Пока Worker не задеплоен: планируй сообщение в Telegram **минимум на +1 час** после публикации в Ghost (cron чинит OG каждые 30 минут).

`state/last-run.json` — scheduled с `updated_at` после `lastRunAt` (scrub, excerpt, обложки). Свежий baseline ничего не обрабатывает.

Посты с уже заполненным excerpt всё равно чистятся, если в HTML/заголовке есть пометки, или если нужна Telegram OG-картинка.

В том же окне `updated_at` чинятся и **published** посты с PNG-обложкой или многострочным excerpt (`FIX_TELEGRAM_OG=1`) — после генерации BotHub-обложек (сами BotHub-обложки уже заливаются как `.jpg`, этот проход — страховка для старых PNG).

Cron **каждые 30 минут**: workflow **Telegram OG fix (frequent)**.

## Автоматизация

GitHub Actions: cron `0 6 * * *` UTC + `workflow_dispatch`. Ручная обработка одной ссылки: Actions → **Prep one post** (поле `post` = URL/slug, опционально `force`).

Публичный `blog.themarfa.name` остаётся за Cloudflare Bot Fight Mode. Jobs, которым нужен Ghost Admin API, открывают SSH-туннель на origin VPS (`scripts/ci-ghost-origin-ssh.sh`) и ходят на `https://blog.themarfa.name` уже мимо challenge.

Secrets: `GHOST_ADMIN_API_KEY`, `HF_TOKEN`, `GROQ_API_KEY` (fallback), `BOTHUB_API_KEY` (обложки), `VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`. Variables: `GHOST_URL`, `HF_TEXT_MODEL`, `BOTHUB_IMAGE_MODEL`, `BOTHUB_IMAGE_MODEL_FALLBACK`, `BOTHUB_IMAGE_SIZE`, `BOTHUB_GEN_SIZE` (публичный URL сайта — не секрет, иначе Job Summary маскирует ссылки).

## Лицензия

[CC BY-NC-SA 4.0 International](https://creativecommons.org/licenses/by-nc-sa/4.0/) — см. [LICENSE](LICENSE).

Некоммерческое использование; производные работы — с тем же лицензированием; указание авторства обязательно.

Layer A Unicode — vendored [watermarks-remover](https://github.com/guillaumemeyer/watermarks-remover) `text_unicode.py` (MIT) in `vendor/watermarks_remover/`. Ghost: `normalize_spaces=False`, без Latin confusables. Weekly Cron sync → PR (`.github/workflows/sync-watermarks-remover.yml`).

## Авторство и поддержка

Код подготовлен с помощью [Cursor](https://cursor.com).

[![Donate](https://img.shields.io/badge/Donate-DonationAlerts-orange)](https://www.donationalerts.com/r/themarfa)
[![Crypto](https://img.shields.io/badge/Crypto-NOWPayments-blue)](https://nowpayments.io/donation/themarfa)

Поддержка проекта:

- [DonationAlerts](https://www.donationalerts.com/r/themarfa)
- [Донат криптой (NOWPayments)](https://nowpayments.io/donation/themarfa)
