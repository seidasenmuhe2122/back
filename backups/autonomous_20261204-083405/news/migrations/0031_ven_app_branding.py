from django.db import migrations, models


def rename_default_brand(apps, schema_editor):
    SystemSetting = apps.get_model('news', 'SystemSetting')
    SystemSetting.objects.filter(app_name='Royal Pro News').update(app_name='VEN APP')



class Migration(migrations.Migration):
    dependencies = [('news', '0030_alter_feedback_status')]

    operations = [
        migrations.AlterField(
            model_name='systemsetting',
            name='app_name',
            field=models.CharField(default='VEN APP', max_length=120),
        ),
        migrations.RunPython(rename_default_brand, migrations.RunPython.noop),
    ]
