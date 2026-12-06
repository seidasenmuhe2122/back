from django.test import SimpleTestCase

from news.management.commands.migrate_legacy_data_to_firestore import Command


class FirestoreMigrationValidationTests(SimpleTestCase):
    def test_accepts_documents_within_firestore_rule_limits(self):
        operations = [
            ('categories', '1', {'name': 'News', 'slug': 'news'}),
            ('tags', '1', {'name': 'Technology', 'slug': 'technology'}),
            ('news', '1', {
                'title': 'A valid title',
                'slug': 'a-valid-title',
                'content': 'Article body',
                'summary': 'Short summary',
                'status': 'published',
            }),
        ]
        self.assertEqual(Command._validate_operations(operations), [])

    def test_rejects_category_and_tag_values_that_rules_would_not_allow_to_update(self):
        operations = [
            ('categories', 'category-1', {'name': 'C' * 81, 'slug': 'category'}),
            ('tags', 'tag-1', {'name': 'T' * 61, 'slug': 'tag'}),
        ]
        errors = Command._validate_operations(operations)
        self.assertEqual(len(errors), 2)
        self.assertEqual({item['field'] for item in errors}, {'name'})

    def test_rejects_articles_that_exceed_current_rules_or_have_unknown_status(self):
        operations = [
            ('news', 'article-1', {
                'title': 'A' * 181,
                'slug': 'article',
                'content': 'Body',
                'summary': 'Summary',
                'status': 'pending-review',
            }),
        ]
        errors = Command._validate_operations(operations)
        self.assertEqual({item['field'] for item in errors}, {'title', 'status'})

    def test_ignores_collections_without_string_length_constraints_here(self):
        operations = [('feedback', 'legacy_1', {'message': 'x' * 5000})]
        self.assertEqual(Command._validate_operations(operations), [])
