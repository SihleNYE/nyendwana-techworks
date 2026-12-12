@extends('layouts.base')

@section('title', 'Choose a new password')

@section('content')
<section class="intro"><p class="eyebrow">Account recovery</p><h1>Choose a new password</h1><p>Reset links expire after the configured short validity window.</p></section>
<section class="panel auth-panel">
    <h2>New password</h2>
    <form method="POST" action="{{ route('password.store') }}">
        @csrf
        <input type="hidden" name="token" value="{{ $request->route('token') }}">
        <div class="field"><label for="email">Account email</label><input id="email" type="email" name="email" value="{{ old('email', $request->email) }}" required autocomplete="email"></div>
        <div class="field"><label for="password">New password</label><input id="password" type="password" name="password" required autocomplete="new-password"></div>
        <div class="field"><label for="password_confirmation">Confirm new password</label><input id="password_confirmation" type="password" name="password_confirmation" required autocomplete="new-password"></div>
        <button class="btn primary" type="submit">Save new password</button>
    </form>
</section>
@endsection
