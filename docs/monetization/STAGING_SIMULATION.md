# Staging-only monetization simulation

Not App Store / Play Billing sandbox: this mode deliberately uses a simulated
store, and the actual Google test rewarded-ad unit. No payment or ad revenue.

* Render: isolated futbol_card_staging database, DEPLOY_STAGE=staging,
  STAGING_DB_BOOTSTRAP=true, STAGING_ENABLE_V3_ONCE=false,
  STAGING_TEST_MONETIZATION=true, MONETIZATION_TEST_PROVIDERS=true.
* One-time audited activation, never automatically overrides a later kill switch.
* Real purchase verifiers are disconnected whenever test providers are active.
* The DB must be marked staging and have no production purchase history.
* Test product catalog accepts only platform test. Ads retain mobile platforms,
  consent, limits, active-match restrictions, and server reward handling.
* Signed staging TestFlight workflow: test_monetization=true. The client
  also checks its compile-time API URL against the exact staging host.
* Test store supplies TEST · 0 TL and uses simulated transaction tokens.
* Google official test ad units do not generate real revenue. After the SDK
  earned callback, staging simulates SSV for the player's verifying session.
  This is not proof of live signed AdMob SSV.
* Never promote the staging build or database to production. Real launch
  requires separate production deployment, live provider configuration,
  test flags disabled, and verified store sandbox/SSV testing.
* If switching away from simulation, disable the test provider and do not
  reuse the staging purchase catalog as the production catalog.
