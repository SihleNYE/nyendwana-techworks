<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <meta name="referrer" content="strict-origin-when-cross-origin">
    <title>@yield('title', 'The Business Nest') · The Business Nest</title>
    <link rel="stylesheet" href="{{ asset('css/business-nest.css') }}">
</head>
<body>
<header class="top">
    <div class="wrap nav">
        <a class="brand" href="{{ route('home') }}" aria-label="The Business Nest home">
            <span class="mark" aria-hidden="true">N</span>
            <span>The Business Nest<small>Nyendwana Techworks</small></span>
        </a>
        <nav aria-label="Main navigation">
            @guest
                <a class="nav-link" href="{{ route('login') }}">Log in</a>
                <a class="nav-link" href="{{ route('register') }}">Create account</a>
            @else
                <a class="nav-link" href="{{ route('dashboard') }}">Owner area</a>
                <form method="POST" action="{{ route('logout') }}" style="display:inline;margin-left:12px">
                    @csrf
                    <button class="nav-link" style="border:0;background:none" type="submit">Log out</button>
                </form>
            @endguest
        </nav>
    </div>
</header>
<div class="ribbon"><div class="wrap">Private pilot foundation · no public listings or payments are enabled</div></div>
<main class="main">
    <div class="wrap">
        @if (session('status'))
            <div class="notice oknote" role="status">{{ session('status') }}</div>
        @endif
        @if ($errors->any())
            <div class="notice error" role="alert">
                <strong>Please check the details below.</strong>
                <ul>@foreach ($errors->all() as $error)<li>{{ $error }}</li>@endforeach</ul>
            </div>
        @endif
        @yield('content')
    </div>
</main>
<footer class="foot">
    <div class="wrap footin">
        <span>The Business Nest · a Nyendwana Techworks foundation build</span>
        <span>Private owner profiles only. Listings, media, reviews and billing are not active.</span>
    </div>
</footer>
</body>
</html>
