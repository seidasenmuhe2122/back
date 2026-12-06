from django.urls import path

from .firebase_article_images import FirebaseArticleImageView


urlpatterns = [
    path(
        'articles/<str:article_id>/image/',
        FirebaseArticleImageView.as_view(),
        name='firebase-article-image',
    ),
]
