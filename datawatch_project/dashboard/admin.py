from django.contrib import admin

from .models import (
    ActivityLog,
    AuditLog,
    DatasetVersion,
    EtlQualityCheck,
    FacilityZone,
    ModelMetric,
    MonitoredUser,
    RiskEvent,
    SimulationRun,
    SystemState,
    UserProfile,
    Workstation,
)

admin.site.register(UserProfile)
admin.site.register(DatasetVersion)
admin.site.register(EtlQualityCheck)
admin.site.register(FacilityZone)
admin.site.register(Workstation)
admin.site.register(SystemState)
admin.site.register(ModelMetric)
admin.site.register(SimulationRun)
admin.site.register(MonitoredUser)
admin.site.register(RiskEvent)
admin.site.register(ActivityLog)
admin.site.register(AuditLog)
