@extends('layouts.base')

@section('title', 'Create business profile')

@section('content')
<section class="intro">
    <p class="eyebrow">Private profile setup</p>
    <h1>Add your business details</h1>
    <p>These details are saved to your owner account only. This foundation has no public profile or listing page.</p>
</section>
<section class="panel auth-panel">
    <form method="POST" action="{{ route('business-profile.store') }}">
        @csrf
        <div class="field">
            <label for="business_name">Business name</label>
            <input id="business_name" name="business_name" value="{{ old('business_name') }}" maxlength="100" required autocomplete="organization">
        </div>
        <div class="field">
            <label for="about">About your business <span class="hint">(optional, up to 1,000 characters)</span></label>
            <textarea id="about" name="about" maxlength="1000">{{ old('about') }}</textarea>
        </div>
        <div class="field">
            <label for="whatsapp_number">Business WhatsApp number</label>
            <input id="whatsapp_number" name="whatsapp_number" value="{{ old('whatsapp_number') }}" maxlength="32" required inputmode="tel" autocomplete="tel" aria-describedby="whatsapp-hint">
            <small id="whatsapp-hint" class="hint">Use digits and optional +, spaces, brackets, dots or hyphens. It stays private in this pilot.</small>
        </div>
        <div class="notice warning">Listings and public contact buttons are not live. Do not add information you do not want stored in this private pilot.</div>
        <button class="btn primary" type="submit">Save private profile</button>
        <a class="btn secondary" href="{{ route('dashboard') }}">Cancel</a>
    </form>
</section>
@endsection
