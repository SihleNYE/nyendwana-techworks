@extends('layouts.base')

@section('title', 'Reset password')

@section('content')
<section class="intro"><p class="eyebrow">Account recovery</p><h1>Reset your password</h1><p>Enter the email address on your owner account. If it can receive account mail, we’ll send a time-limited reset link.</p></section>
<section class="panel auth-panel">
    <h2>Request a reset link</h2>
    <form method="POST" action="{{ route('password.email') }}">
        @csrf
        <div class="field"><label for="email">Account email</label><input id="email" type="email" name="email" value="{{ old('email') }}" required autocomplete="email" autofocus></div>
        <button class="btn primary" type="submit">Send reset link</button>
    </form>
    <p class="muted"><a href="{{ route('login') }}">Back to log in</a></p>
</section>
@endsection
