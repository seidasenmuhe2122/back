import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0003_customuser_firebase_uid'),
        ('news', '0024_adminmobilesession'),
    ]

    operations = [
        migrations.AddField(
            model_name='dashboardwidgetconfig',
            name='user',
            field=models.ForeignKey(
                blank=True,
                null=True,
                on_delete=django.db.models.deletion.CASCADE,
                related_name='dashboard_widget_configs',
                to=settings.AUTH_USER_MODEL,
            ),
        ),
    ]