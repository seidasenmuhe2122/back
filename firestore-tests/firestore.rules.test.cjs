const fs = require('node:fs');
const path = require('node:path');
const { after, before, beforeEach, describe, it } = require('mocha');
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');
const {
  Bytes,
  collection,
  doc,
  getCountFromServer,
  getDoc,
  getDocs,
  setDoc,
  deleteDoc,
  limit,
  query,
  serverTimestamp,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} = require('firebase/firestore');

const PROJECT_ID = 'ven-app-eefd2';
let testEnv;

const adminClaims = (role) => ({
  sub: `${role}-uid`,
  user_id: `${role}-uid`,
  email: `${role}@venapp.test`,
  email_verified: true,
  role,
});

async function seedAdmin(role, { active = true, includeActive = true } = {}) {
  const uid = `${role}-uid`;
  const roleDocument = { role };
  if (includeActive) roleDocument.active = active;
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'adminRoles', uid), roleDocument);
  });
  return testEnv.authenticatedContext(uid, adminClaims(role)).firestore();
}

async function seedNews(id, status = 'published') {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'news', id), {
      title: `Test ${id}`,
      slug: id,
      content: 'Test content',
      summary: 'Test summary',
      status,
      updatedBy: 'seed',
    });
  });
}

describe('VEN APP Firestore Security Rules', function () {
  before(async function () {
    const host = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';
    const [hostname, port] = host.split(':');
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        host: hostname,
        port: Number(port),
        rules: fs.readFileSync(path.resolve(__dirname, '..', 'firestore.rules'), 'utf8'),
      },
    });
  });

  beforeEach(async function () {
    await testEnv.clearFirestore();
    await seedNews('published-1', 'published');
    await seedNews('draft-1', 'draft');
  });

  after(async function () {
    if (testEnv) await testEnv.cleanup();
  });

  it('allows public reads of published news', async function () {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(getDoc(doc(db, 'news', 'published-1')));
  });

  it('denies public reads of drafts', async function () {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, 'news', 'draft-1')));
  });

  it('allows an active, verified editor with matching claim and role document to publish', async function () {
    const db = await seedAdmin('editor');
    const articleRef = doc(db, 'news', 'editor-created');
    const batch = writeBatch(db);
    batch.set(articleRef, {
      title: 'Editor article', slug: 'editor-article', content: 'Body', summary: 'Summary',
      status: 'published',
      imageUrl: 'firestore://news/editor-created/images/cover',
      imageContentType: 'image/jpeg',
      hasCoverImage: true,
      updatedBy: 'editor-uid',
    });
    batch.set(doc(articleRef, 'images', 'cover'), {
      data: Bytes.fromUint8Array(new Uint8Array([0xff, 0xd8, 0xff])),
      contentType: 'image/jpeg',
      size: 3,
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
  });

  it('denies publishing an article without an image URL', async function () {
    const db = await seedAdmin('editor');
    await assertFails(setDoc(doc(db, 'news', 'editor-no-image'), {
      title: 'Editor article', slug: 'editor-article', content: 'Body', summary: 'Summary',
      status: 'published', updatedBy: 'editor-uid',
    }));
  });

  it('denies changing a draft to published without a cover image', async function () {
    const db = await seedAdmin('editor');
    await assertFails(updateDoc(doc(db, 'news', 'draft-1'), {
      status: 'published',
      updatedBy: 'editor-uid',
    }));
  });

  it('denies publishing an external image URL without a Firestore cover image', async function () {
    const db = await seedAdmin('editor');
    await assertFails(setDoc(doc(db, 'news', 'editor-external-image'), {
      title: 'Editor article', slug: 'editor-article', content: 'Body', summary: 'Summary',
      status: 'published',
      imageUrl: 'https://images.example.test/editor.jpg',
      updatedBy: 'editor-uid',
    }));
  });

  it('denies publishing a Firestore image URL without a cover document', async function () {
    const db = await seedAdmin('editor');
    await assertFails(setDoc(doc(db, 'news', 'editor-missing-cover'), {
      title: 'Editor article', slug: 'editor-article', content: 'Body', summary: 'Summary',
      status: 'published',
      imageUrl: 'firestore://news/editor-missing-cover/images/cover',
      imageContentType: 'image/jpeg',
      hasCoverImage: true,
      updatedBy: 'editor-uid',
    }));
  });

  it('allows an active admin role when the optional active field is omitted', async function () {
    const db = await seedAdmin('editor', { includeActive: false });
    await assertSucceeds(setDoc(doc(db, 'categories', 'editor-category'), {
      name: 'World', slug: 'world', isActive: true,
    }));
    await assertSucceeds(setDoc(doc(db, 'news', 'editor-draft'), {
      title: 'Editor draft', slug: 'editor-draft', content: 'Body', summary: 'Summary',
      status: 'draft', updatedBy: 'editor-uid',
    }));
    await assertSucceeds(setDoc(doc(db, 'publicAnnouncements', 'editor-announcement'), {
      title: 'Update', body: 'Message', status: 'unpublished',
    }));
  });

  it('allows an admin to save and replace a news cover image', async function () {
    const db = await seedAdmin('superadmin');
    const articleRef = doc(db, 'news', 'cover-test');
    const imageRef = doc(articleRef, 'images', 'cover');

    for (let attempt = 0; attempt < 2; attempt++) {
      const batch = writeBatch(db);
      batch.set(articleRef, {
        id: 'cover-test',
        title: 'Published article with cover',
        slug: 'published-article-with-cover',
        summary: 'Updated summary',
        content: 'Updated content',
        status: 'published',
        categoryId: 7,
        categoryName: 'World',
        tagIds: [],
        authorName: '',
        publisherName: '',
        searchTokens: ['published', 'article', 'cover'],
        imageUrl: 'firestore://news/cover-test/images/cover',
        publishedAt: serverTimestamp(),
        imageContentType: 'image/jpeg',
        imageUpdatedAt: serverTimestamp(),
        hasCoverImage: true,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        updatedBy: 'superadmin-uid',
        authorUid: 'superadmin-uid',
        editorRole: 'superadmin',
      }, { merge: true });
      batch.set(imageRef, {
        data: Bytes.fromUint8Array(new Uint8Array([0xff, 0xd8, 0xff])),
        contentType: 'image/jpeg',
        size: 3,
        updatedAt: serverTimestamp(),
      });
      await assertSucceeds(batch.commit());
    }

    const publicDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(getDoc(doc(publicDb, 'news', 'cover-test', 'images', 'cover')));
  });

  it('allows the dashboard count and published-article queries for an active admin', async function () {
    const db = await seedAdmin('editor', { includeActive: false });
    const today = Timestamp.fromDate(new Date());
    const users = collection(db, 'users');
    const articles = collection(db, 'news');
    const feedback = collection(db, 'feedback');
    const events = collection(db, 'analyticsEvents');
    const notifications = collection(db, 'adminNotifications');
    const categories = collection(db, 'categories');
    const dashboardQueries = [
      articles,
      query(articles, where('status', '==', 'published')),
      query(articles, where('status', '==', 'draft')),
      users,
      query(users, where('isActive', '==', false)),
      query(users, where('createdAt', '>=', today)),
      feedback,
      query(feedback, where('status', '==', 'open')),
      query(events, where('createdAt', '>=', today), where('event', '==', 'article_view')),
      query(notifications, where('status', '==', 'sent')),
      categories,
    ];

    await Promise.all(dashboardQueries.map((ref) => assertSucceeds(getCountFromServer(ref))));
    await assertSucceeds(getDocs(query(articles, where('status', '==', 'published'), limit(1000))));
  });

  it('denies an editor the ability to delete articles', async function () {
    const db = await seedAdmin('editor');
    await assertFails(deleteDoc(doc(db, 'news', 'draft-1')));
  });

  it('allows a superadmin to delete articles', async function () {
    const db = await seedAdmin('superadmin');
    await assertSucceeds(deleteDoc(doc(db, 'news', 'draft-1')));
  });

  it('denies a token role that does not match the trusted role document', async function () {
    await seedAdmin('editor');
    const forgedRoleDb = testEnv.authenticatedContext('editor-uid', adminClaims('superadmin')).firestore();
    await assertFails(setDoc(doc(forgedRoleDb, 'news', 'forged-role-write'), {
      title: 'Blocked', slug: 'blocked', content: 'Body', summary: 'Summary',
      status: 'draft', updatedBy: 'editor-uid',
    }));
  });

  it('denies client writes to the trusted admin role registry', async function () {
    const db = testEnv.authenticatedContext('ordinary-user', {
      sub: 'ordinary-user', user_id: 'ordinary-user', email: 'user@venapp.test', email_verified: true,
    }).firestore();
    await assertFails(setDoc(doc(db, 'adminRoles', 'ordinary-user'), {
      role: 'editor', active: true,
    }));
  });

  it('denies an admin whose role document is inactive', async function () {
    const db = await seedAdmin('editor', { active: false });
    await assertFails(setDoc(doc(db, 'news', 'inactive-admin-write'), {
      title: 'Blocked', slug: 'blocked', content: 'Body', summary: 'Summary',
      status: 'draft', updatedBy: 'editor-uid',
    }));
  });

  it('denies a user from assigning themselves an admin role', async function () {
    const db = testEnv.authenticatedContext('ordinary-user', {
      sub: 'ordinary-user', user_id: 'ordinary-user', email: 'user@venapp.test', email_verified: true,
    }).firestore();
    await assertFails(setDoc(doc(db, 'adminRoles', 'ordinary-user'), {
      role: 'superadmin', active: true,
    }));
  });

  it('allows a user to create their own subscriber profile only', async function () {
    const db = testEnv.authenticatedContext('subscriber-1', {
      sub: 'subscriber-1', user_id: 'subscriber-1', email: 'subscriber@venapp.test', email_verified: true,
    }).firestore();
    await assertSucceeds(setDoc(doc(db, 'users', 'subscriber-1'), {
      uid: 'subscriber-1', username: 'subscriber', email: 'subscriber@venapp.test',
      displayName: 'Subscriber', role: 'subscriber',
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(db, 'users', 'another-user'), {
      uid: 'another-user', username: 'intruder', email: 'subscriber@venapp.test',
      displayName: 'Intruder', role: 'subscriber',
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));
  });

  it('allows a user to write only their own bookmark', async function () {
    const db = testEnv.authenticatedContext('subscriber-2', {
      sub: 'subscriber-2', user_id: 'subscriber-2', email: 'subscriber2@venapp.test', email_verified: true,
    }).firestore();
    await assertSucceeds(setDoc(doc(db, 'users', 'subscriber-2', 'bookmarks', 'published-1'), {
      articleId: 'published-1', title: 'Saved', summary: 'Summary', categoryName: 'News',
      savedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(db, 'users', 'someone-else', 'bookmarks', 'published-1'), {
      articleId: 'published-1', title: 'Saved', summary: 'Summary', categoryName: 'News',
      savedAt: serverTimestamp(),
    }));
  });

  it('denies writes to unmatched collections by default', async function () {
    const db = testEnv.authenticatedContext('ordinary-user', {
      sub: 'ordinary-user', user_id: 'ordinary-user', email: 'user@venapp.test', email_verified: true,
    }).firestore();
    await assertFails(setDoc(doc(db, 'unmappedCollection', 'item'), { value: true }));
  });
});
