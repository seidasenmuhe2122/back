# Firestore Schema

> **Spark-compatible image path:** Article images use the existing Firestore
> database through the existing Django API and Firebase Admin SDK. The Flutter
> client never writes article documents or image bytes directly. No Firebase
> Storage, Cloud Functions, billing upgrade, or new provider is required.
> See [FIREBASE_SPARK_ONLY_ARCHITECTURE.md](./FIREBASE_SPARK_ONLY_ARCHITECTURE.md).

## Design principles

- Stable document IDs for users, articles, and notifications
- Server timestamps for all mutating records
- Defensive validation before writes
- Keep image bytes out of article documents and feed reads
- Store each image in its own Firestore document, below the 1 MiB per-document
  limit, and use the Django API for authorized writes and image responses
- Scalable, query-friendly structures for list screens and pagination

## Collections

### users
- `uid` (string, primary key)
- `email`
- `displayName`
- `photoUrl`
- `createdAt`
- `updatedAt`
- `role`
- `status`
- `emailVerified`

### userProfiles
- `userId`
- `bio`
- `favoriteCategories`
- `notificationsEnabled`
- `lastSeenAt`

### news
- `id` (stable article ID, compatible where possible with legacy IDs)
- `slug`
- `title`
- `summary`
- `content`
- `status` (`draft`, `published`, `archived`)
- `categoryId`
- `authorUid`
- `publishedAt`
- `createdAt`
- `updatedAt`
- `featured`
- `imageContentType` (image stored in the `images/cover` subdocument)
- `imageUpdatedAt` (version for cache invalidation)
- `imageUrl`, `imageStoragePath` (legacy fields; removed when the image changes)
- `tags[]`

### `news/{articleId}/images/cover`
- `data` (Firestore bytes; Django Firebase Admin reads/writes Python `bytes`)
- `contentType` (`image/jpeg`, `image/png`, or `image/webp`)
- `updatedAt` (server timestamp)

The image payload is limited to 1,047,552 bytes, reserving 1 KiB for document
metadata within Firestore's 1 MiB document limit. Django validates image
contents, MIME type, and size; writes the image and parent metadata atomically.
The implemented endpoint (available after the existing Django API is deployed) is
`/api/v1/articles/{articleId}/image/`: published images can be read publicly,
draft previews and all writes require the verified Firebase Super Admin role.
Firestore client rules remain unchanged and continue to deny article writes.

### categories
- `id`
- `name`
- `slug`
- `order`
- `isActive`

### comments
- `id`
- `articleId`
- `userId`
- `body`
- `createdAt`
- `parentId` (nullable)

### bookmarks
- `id`
- `userId`
- `articleId`
- `createdAt`

### notifications
- `id`
- `userId`
- `type`
- `title`
- `body`
- `data`
- `readAt`
- `createdAt`
- `deepLink`

### adminSettings
- `key`
- `value`
- `updatedAt`

### appSettings
- `version`
- `maintenanceMode`
- `appMinimumVersion`
- `updatedAt`

### auditLogs
- `id`
- `actorUid`
- `action`
- `targetType`
- `targetId`
- `createdAt`
- `meta`

## Validation rules

- All writes must be authenticated where required
- User can only write their own profile data
- Only trusted admin functions may mutate adminSettings or article status transitions
- Use Firestore security rules to prevent privilege escalation

## Notes
This schema is a migration target, not a deployed production database. The live Firestore database must be created and validated in the actual Firebase project before production release.
