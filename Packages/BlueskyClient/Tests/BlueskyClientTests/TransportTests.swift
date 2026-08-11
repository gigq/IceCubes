import Foundation
import Testing
@testable import BlueskyClient

struct TransportTests {
  @Test
  func appViewRequestsUseProxyAndKeepResourceNonceSeparate() async throws {
    let store = InMemoryBlueskyCredentialStore()
    let key = DPoPKey()
    let session = BlueskyOAuthSession(
      credentialReference: "did:plc:test",
      did: "did:plc:test",
      handle: "test.example",
      pdsURL: URL(string: "https://pds.example")!,
      issuer: URL(string: "https://auth.example")!,
      accessToken: "access",
      refreshToken: "refresh",
      tokenType: "DPoP",
      scope: "atproto transition:generic",
      expiresAt: .now.addingTimeInterval(600),
      authorizationServerDPoPNonce: "authorization-nonce",
      resourceServerDPoPNonce: "resource-nonce"
    )
    await store.save(session: session)
    await store.save(privateKey: key.rawRepresentation, reference: session.credentialReference)

    let recorder = RequestRecorder()
    let oauth = BlueskyOAuthService(store: store)
    let transport = BlueskyXRPCTransport(
      credentialReference: session.credentialReference,
      store: store,
      oauthService: oauth
    ) { request in
      await recorder.record(request)
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["DPoP-Nonce": "next-resource-nonce"]
      )!
      return (Data("{\"ok\":true}".utf8), response)
    }

    let _: TestResponse = try await transport.get("app.bsky.feed.getTimeline")
    let recordedRequest = await recorder.request
    let request = try #require(recordedRequest)
    #expect(request.value(forHTTPHeaderField: "atproto-proxy") == "did:web:api.bsky.app#bsky_appview")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "DPoP access")

    let storedSession = await store.session(reference: session.credentialReference)
    let updated = try #require(storedSession)
    #expect(updated.authorizationServerDPoPNonce == "authorization-nonce")
    #expect(updated.resourceServerDPoPNonce == "next-resource-nonce")
  }

  @Test
  func rejectsDPoPResponseWithoutServerNonce() async throws {
    let store = InMemoryBlueskyCredentialStore()
    let key = DPoPKey()
    let session = BlueskyOAuthSession(
      credentialReference: "did:plc:test",
      did: "did:plc:test",
      handle: "test.example",
      pdsURL: URL(string: "https://pds.example")!,
      issuer: URL(string: "https://auth.example")!,
      accessToken: "access",
      refreshToken: "refresh",
      tokenType: "DPoP",
      scope: "atproto transition:generic",
      expiresAt: .now.addingTimeInterval(600)
    )
    await store.save(session: session)
    await store.save(privateKey: key.rawRepresentation, reference: session.credentialReference)

    let oauth = BlueskyOAuthService(store: store)
    let transport = BlueskyXRPCTransport(
      credentialReference: session.credentialReference,
      store: store,
      oauthService: oauth
    ) { request in
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: nil
      )!
      return (Data("{\"ok\":true}".utf8), response)
    }

    await #expect(throws: BlueskyXRPCError.missingDPoPNonce) {
      let _: TestResponse = try await transport.get("app.bsky.feed.getTimeline")
    }
  }
}

private struct TestResponse: Decodable, Sendable {
  let ok: Bool
}

private actor RequestRecorder {
  private(set) var request: URLRequest?

  func record(_ request: URLRequest) {
    self.request = request
  }
}
