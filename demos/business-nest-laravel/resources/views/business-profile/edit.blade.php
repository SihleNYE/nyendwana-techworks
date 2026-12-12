@extends('layouts.base')

@section('title', 'Edit business profile')

@section('content')
<section class="intro">
    <p class="eyebrow">Owner-only profile</p>
    <h1>Edit business details</h1>
    <p>Only the account that owns this profile can view or change it. No public profile route is enabled.</p>
</section>
<section class="panel auth-panel">
    <form method="POST" action="{{ route('business-profile.update', $profile) }}">
        @csrf
        @method('PATCH')
        <div class="field">
            <label for="business_name">Business name</label>
            <input id="business_name" name="business_name" value="{{ old('business_name', $profile->business_name) }}" maxlength="100" required autocomplete="organization">
        </div>
        <div class="field">
            <label for="about">About your business <span class="hint">(optional, up to 1,000 characters)</span></label>
            <textarea id="about" name="about" maxlength="1000">{{ old('about', $profile->about) }}</textarea>
        </div>
        <div class="field">
            <label for="whatsapp_number">Business WhatsApp number</label>
            <input id="whatsapp_number" name="whatsapp_number" value="{{ old('whatsapp_number', $profile->whatsapp_number) }}" maxlength="32" required inputmode="tel" autocomplete="tel" aria-describedby="whatsapp-hint">
            <small id="whatsapp-hint" class="hint">Use digits and optional +, spaces, brackets, dots or hyphens. It stays private in this pilot.</small>
        </div>
        <div class="notice warning">Listings, public contact buttons and uploads are not live. The login email is never displayed in this profile.</div>
        <button class="btn primary" type="submit">Save changes</button>
        <a class="btn secondary" href="{{ route('dashboard') }}">Cancel</a>
    </form>
</section>
@endsection
