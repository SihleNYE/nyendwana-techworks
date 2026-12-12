@extends('layouts.base')

@section('title', 'Confirm password')

@section('content')
<section class="intro"><p class="eyebrow">Security check</p><h1>Confirm your password</h1><p>Please re-enter your password to continue.</p></section>
<section class="panel auth-panel">
    <form method="POST" action="{{ route('password.confirm') }}">
        @csrf
        <div class="field"><label for="password">Password</label><input id="password" type="password" name="password" required autocomplete="current-password" autofocus></div>
        <button class="btn primary" type="submit">Confirm</button>
    </form>
</section>
@endsection
