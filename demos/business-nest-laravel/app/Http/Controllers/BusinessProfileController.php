<?php

namespace App\Http\Controllers;

use App\Models\BusinessProfile;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Illuminate\View\View;

class BusinessProfileController extends Controller
{
    public function create(Request $request): View|RedirectResponse
    {
        $profile = $request->user()->businessProfile;

        if ($profile) {
            return redirect()->route('business-profile.edit', $profile);
        }

        return view('business-profile.create');
    }

    public function store(Request $request): RedirectResponse
    {
        $data = $this->validatedProfile($request);
        $profile = $request->user()->businessProfile()->firstOrCreate(
            ['user_id' => $request->user()->getKey()],
            $data,
        );

        if (! $profile->wasRecentlyCreated) {
            return redirect()->route('business-profile.edit', $profile)
                ->with('status', 'Your profile already exists. You can update it here.');
        }

        return redirect()->route('dashboard')->with('status', 'Your private business profile is saved.');
    }

    public function edit(BusinessProfile $businessProfile): View
    {
        Gate::authorize('view', $businessProfile);

        return view('business-profile.edit', ['profile' => $businessProfile]);
    }

    public function update(Request $request, BusinessProfile $businessProfile): RedirectResponse
    {
        Gate::authorize('update', $businessProfile);
        $businessProfile->update($this->validatedProfile($request));

        return redirect()->route('dashboard')->with('status', 'Your private business profile is updated.');
    }

    private function validatedProfile(Request $request): array
    {
        return $request->validate([
            'business_name' => ['required', 'string', 'max:100'],
            'about' => ['nullable', 'string', 'max:1000'],
            'whatsapp_number' => ['required', 'string', 'max:32', 'regex:/^[0-9+() .-]+$/'],
        ]);
    }
}
