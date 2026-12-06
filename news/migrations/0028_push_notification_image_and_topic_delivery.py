from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('news', '0027_article_publisher'),
    ]

    operations = [
        migrations.AddField(
            model_name='pushnotification',
            name='image_url',
            field=models.URLField(blank=True, max_length=2048),
        ),
        migrations.AddField(
            model_name='pushnotification',
            name='topic_sent_at',
            field=models.DateTimeField(blank=True, null=True),
        ),
    ]
