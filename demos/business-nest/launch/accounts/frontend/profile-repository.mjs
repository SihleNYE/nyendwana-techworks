export const PROFILE_SELECT = "id,owner_id,business_name,about,whatsapp_number,publicly_visible,written_reviews_enabled,created_at";

function parameters(input) {
  return {
    p_business_name: input.business_name,
    p_whatsapp_number: input.whatsapp_number,
    p_about: input.about,
    p_publicly_visible: input.publicly_visible,
    p_written_reviews_enabled: input.written_reviews_enabled
  };
}

export function createProfileRepository(client) {
  async function findOwned(ownerId) {
    const { data, error } = await client.from("business_profiles").select(PROFILE_SELECT).eq("owner_id", ownerId).maybeSingle();
    if (error) throw error;
    return data;
  }
  return {
    findOwned,
    async createOwned(ownerId, payload) {
      const { error } = await client.rpc("create_business_profile", parameters(payload));
      if (error) throw error;
      const profile = await findOwned(ownerId);
      if (!profile) throw new Error("Could not load your new profile. Please refresh.");
      return profile;
    },
    async updateOwned(ownerId, profileId, payload) {
      const { error } = await client.rpc("update_business_profile", parameters(payload));
      if (error) throw error;
      const profile = await findOwned(ownerId);
      if (!profile || profile.id !== profileId) throw new Error("Could not load your updated profile. Please refresh.");
      return profile;
    }
  };
}
