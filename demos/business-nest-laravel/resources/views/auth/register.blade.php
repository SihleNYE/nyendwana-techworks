@extends('layouts.base')

@section('title', 'Create account')

@section('content')
<section class="intro"><p class="eyebrow">Verified owner account</p><h1>Create your account</h1><p>We’ll send a verification link before you can enter the private owner area.</p></section>
<section class="panel auth-panel">
    <h2>Register</h2>
    <form method="POST" action="{{ route('register') }}">
        @csrf
        <div class="field"><label for="name">Your name</label><input id="name" name="name" value="{{ old('name') }}" maxlength="255" required autocomplete="name" autofocus></div>
        <div class="field"><label for="email">Private account email</label><input id="email" type="email" name="email" value="{{ old('email') }}" maxlength="255" required autocomplete="email"></div>
        <div class="field"><label for="password">Password</label><input id="password" type="password" name="password" required autocomplete="new-password"></div>
        <div class="field"><label for="password_confirmation">Confirm password</label><input id="password_confirmation" type="password" name="password_confirmation" required autocomplete="new-password"></div>
        <button class="btn primary" type="submit">Create account</button>
    </form>
    <p class="muted">Already registered? <a href="{{ route('login') }}">Log in</a></p>
    <p class="hint">Your account email is for sign-in and verification; it is not published as a business contact.</p>
</section>
@endsection
