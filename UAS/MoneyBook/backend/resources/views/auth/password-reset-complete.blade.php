<!doctype html>
<html lang="{{ $language ?? 'id' }}">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>MoneyBook</title>
<main style="max-width:480px;margin:48px auto;padding:24px;font:16px system-ui;color:#2d2113">
@if ($verified ?? false)
<h1>{{ __('moneybook_account.verified_heading', [], $language ?? 'id') }}</h1>
<p>{{ __('moneybook_account.verified_body', [], $language ?? 'id') }}</p>
@else
<h1>{{ __('moneybook_account.changed_heading', [], $language ?? 'id') }}</h1>
<p>{{ __('moneybook_account.changed_body', [], $language ?? 'id') }}</p>
@endif
</main>
</html>
