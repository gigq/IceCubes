import SocialCore

struct UnifiedProfileDestination: Hashable, Identifiable {
  let post: SocialPost

  var id: SocialPostID { post.id }
}

struct UnifiedConversationDestination: Hashable, Identifiable {
  let post: SocialPost

  var id: SocialPostID { post.id }
}
