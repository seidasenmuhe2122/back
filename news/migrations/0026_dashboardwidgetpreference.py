import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0003_customuser_firebase_uid'),
        ('news', '0025_dashboardwidgetconfig_user'),
    ]

    operations = [
        migrations.CreateModel(
            name='DashboardWidgetPreference',
            fields=[
                (
                    'id',
                    models.BigAutoField(
                        auto_created=True,
                        primary_key=True,
                        serialize=False,
                        verbose_name='ID',
                    ),
                ),
                (
                    'user',
                    models.OneToOneField(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name='dashboard_widget_preference',
                        to=settings.AUTH_USER_MODEL,
                    ),
                ),
            ],
        ),
    ]