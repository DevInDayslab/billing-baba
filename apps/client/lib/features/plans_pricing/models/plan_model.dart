enum PlanPlatform { desktopMobile, desktop, mobile }

enum PlanDuration { oneYear, threeYears }

extension PlanPlatformLabel on PlanPlatform {
  String get label => switch (this) {
    PlanPlatform.desktopMobile => 'Desktop + Mobile',
    PlanPlatform.desktop => 'Desktop',
    PlanPlatform.mobile => 'Mobile',
  };
}

extension PlanDurationLabel on PlanDuration {
  String get label => switch (this) {
    PlanDuration.oneYear => '1 Year',
    PlanDuration.threeYears => '3 Years',
  };
}
