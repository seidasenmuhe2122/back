from django.test import TestCase
from django.urls import reverse


class PublicLegalPagesTests(TestCase):
    def test_privacy_policy_is_public_and_identifies_controller(self):
        response = self.client.get(reverse('privacy_policy'))

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'VEN APP Privacy Policy')
        self.assertContains(response, 'Seid Asen Muhe')
        self.assertContains(response, 'xiosnipers12@gmail.com')
        self.assertContains(response, 'Firebase Authentication')
        self.assertContains(response, 'does not include public registration')
        self.assertContains(response, 'Django backend source')
        self.assertContains(response, reverse('account_deletion'))

    def test_account_deletion_page_describes_the_existing_backend_request_path(self):
        response = self.client.get(reverse('account_deletion'))

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'Django backend source')
        self.assertContains(response, 'does not represent an in-app account deletion flow')
        self.assertNotContains(response, 'Delete from the app')
        self.assertContains(
            response,
            'mailto:xiosnipers12@gmail.com?subject=VEN%20APP%20account%20deletion%20request',
        )
        self.assertContains(response, reverse('privacy_policy'))
