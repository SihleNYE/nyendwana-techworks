@extends('layouts.base')

@section('title', 'Log in')

@section('content')
<section class="intro"><p class="eyebrow">Owner account</p><h1>Welcome back</h1><p>Log in to manage your private business profile.</p></section>
<section class="panel auth-panel">
    <h2>Log in</h2>
    <form method="POST" action="{{ route('login') }}">
        @csrf
        <div class="field"><label for="email">Email address</label><input id="email" type="email" name="email" value="{{ old('email') }}" required autofocus autocomplete="username"></div>
        <div class="field"><label for="password">Password</label><input id="password" type="password" name="password" required autocomplete="current-password"></div>
        <label class="check-row"><input type="checkbox" name="remember" value="1"><span><strong>Remember me</strong><small>Keep this device signed in.</small></span></label>
        <button class="btn primary" type="submit">Log in</button>
        <p class="muted"><a href="{{ route('password.request') }}">Forgot your password?</a></p>
    </form>
    <p class="muted">Need an account? <a href="{{ route('register') }}">Register here</a></p>
</section>
@endsection
