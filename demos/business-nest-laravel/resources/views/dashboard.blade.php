@extends('layouts.base')

@section('title', 'Owner area')

@section('content')
@php($profile = auth()->user()->businessProfile)
<section class="intro">
    <p class="eyebrow">Verified owner area</p>
    <h1>Your private workspace</h1>
    <p>Manage the basic details attached to your owner account. Your account email stays private and is not shown on a public page.</p>
</section>
<div class="account-grid">
    <section class="panel">
        <h3>Business profile</h3>
        @if ($profile)
            <p><strong>{{ $profile->business_name }}</strong></p>
            @if ($profile->about)<p class="muted">{{ $profile->about }}</p>@endif
            <p class="muted">WhatsApp: {{ $profile->whatsapp_number }}</p>
            <a class="btn primary" href="{{ route('business-profile.edit', $profile) }}">Edit private profile</a>
        @else
            <p class="muted">You have not added your business details yet. This profile is visible only in your signed-in owner area during this foundation stage.</p>
            <a class="btn primary" href="{{ route('business-profile.create') }}">Create business profile</a>
        @endif
    </section>
    <aside class="panel side-panel">
        <h3>Still in groundwork</h3>
        <p class="muted">This project does not publish profiles. You cannot create listings, upload media, collect reviews, take payments or start a subscription here.</p>
        <ul>
            <li>Email verification is required.</li>
            <li>Profile changes are restricted to their owner.</li>
            <li>Login email is separate from any public contact details; no public email is collected here.</li>
        </ul>
    </aside>
</div>
@endsection
