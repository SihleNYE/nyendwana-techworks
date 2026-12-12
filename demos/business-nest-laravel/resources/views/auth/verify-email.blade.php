@extends('layouts.base')

@section('title', 'Verify email')

@section('content')
<section class="intro"><p class="eyebrow">One more security step</p><h1>Verify your email</h1><p>Confirm the email address you used to register before opening the owner area.</p></section>
<section class="panel auth-panel">
    <h2>Check your inbox</h2>
    <p class="muted">We sent a verification link to your account email. If it has not arrived, you can request another one.</p>
    @if (session('status') === 'verification-link-sent')
        <div class="notice oknote" role="status">A fresh verification link has been sent.</div>
    @endif
    <form method="POST" action="{{ route('verification.send') }}">
        @csrf
        <button class="btn primary" type="submit">Resend verification email</button>
    </form>
</section>
@endsection
