from pathlib import Path
from django.db import migrations


def apply_postgis_objects(apps, schema_editor):
    if schema_editor.connection.vendor != 'postgresql':
        return
    sql_path = Path(__file__).resolve().parents[3] / 'database' / '02_postgis_spatial_columns_triggers_views_rbac.sql'
    if sql_path.exists():
        sql_text = sql_path.read_text(encoding='utf-8')
        with schema_editor.connection.cursor() as cursor:
            cursor.execute(sql_text)


class Migration(migrations.Migration):
    dependencies = [
        ('dashboard', '0002_datasetversion_facilityzone_and_more'),
    ]

    operations = [
        migrations.RunPython(apply_postgis_objects, reverse_code=migrations.RunPython.noop),
    ]
