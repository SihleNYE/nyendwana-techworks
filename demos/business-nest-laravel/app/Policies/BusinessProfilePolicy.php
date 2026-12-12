<?php

namespace App\Policies;

use App\Models\BusinessProfile;
use App\Models\User;

class BusinessProfilePolicy
{
    public function view(User $user, BusinessProfile $profile): bool
    {
        return $user->is($profile->user);
    }

    public function update(User $user, BusinessProfile $profile): bool
    {
        return $user->is($profile->user);
    }
}
