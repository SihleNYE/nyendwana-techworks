@extends('layouts.base')

@section('title', 'Welcome')

@section('content')
<section class="intro">
    <p class="eyebrow">A small-business discovery idea</p>
    <h1>Make room to grow.</h1>
    <p>The Business Nest is being built to help local businesses introduce what they do and grow toward their own websites.</p>
</section>
<section class="panel auth-panel">
    <h2>Owner account foundation</h2>
    <p class="muted">This is a private Laravel and MySQL foundation for account security and owner profile management. New accounts must verify their email before opening the owner area.</p>
    <div class="notice warning"><strong>Not a live listing service.</strong> Public business pages, posts, uploads, subscriptions, Paystack payments, likes and reviews are intentionally unavailable in this build.</div>
    <p><a class="btn primary" href="{{ route('register') }}">Create an owner account</a></p>
    <p class="muted">Already registered? <a href="{{ route('login') }}">Log in</a></p>
</section>
@endsection
