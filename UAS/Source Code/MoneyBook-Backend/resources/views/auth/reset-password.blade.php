<!doctype html>
<html lang="{{ $language }}">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>{{ __('moneybook_account.reset_title', [], $language) }}</title>
<style>
body{background:#faf7ef;color:#2d2113;font:16px system-ui;margin:0;padding:24px}
main{max-width:480px;margin:32px auto;background:white;border:1px solid #e5dbcc;border-radius:16px;padding:24px}
label,input,button{display:block;margin-top:12px}input,button{font:inherit;padding:10px;border-radius:8px}
input{box-sizing:border-box;width:100%;border:1px solid #8b795e}button{border:0;background:#f0bf54;color:#29200e;cursor:pointer}
</style>
<main>
<h1>{{ __('moneybook_account.reset_heading', [], $language) }}</h1>
@if ($errors->any())
<ul role="alert">@foreach ($errors->all() as $error)<li>{{ $error }}</li>@endforeach</ul>
@endif
<form method="post" action="{{ route('password.update', [], false) }}">
    @csrf
    <input type="hidden" name="token" value="{{ $token }}">
    <input type="hidden" name="language" value="{{ $language }}">
    <label for="email">{{ __('moneybook_account.email', [], $language) }}</label>
    <input id="email" type="email" name="email" value="{{ old('email', $email) }}" autocomplete="email" required maxlength="255">
    <label for="password">{{ __('moneybook_account.new_password', [], $language) }}</label>
    <input id="password" type="password" name="password" autocomplete="new-password" required minlength="8" maxlength="72">
    <label for="confirmation">{{ __('moneybook_account.confirm_password', [], $language) }}</label>
    <input id="confirmation" type="password" name="password_confirmation" autocomplete="new-password" required minlength="8" maxlength="72">
    <button type="submit">{{ __('moneybook_account.save_password', [], $language) }}</button>
</form>
</main>
</html>
