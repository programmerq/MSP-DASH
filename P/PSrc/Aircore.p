// Stock tach/speedo driver (aircore/aircore.ino loop() + wantedAngle()).
//  * LIVE mode: needle shows the hub's value if heard within LOST_MS (1500 ms), else the start of the scale.
//  * TARGET / SWEEP / ANGLE test modes (hub's Stock gauges page or serial) are NOT tied to the car's state in
//    upstream: nothing returns the gauge to LIVE when the engine starts or the hub goes away.
// Time is abstracted: one eAcStep = 500 ms, so LOST_MS = 3 steps and HUNT_MS (5 s) = 10 steps.
// Policies modelled:
//   AC_NONE   upstream.
//   HUB_LOST  first proposal (withdrawn): back to LIVE after HUNT_MS without the hub.
//   IN_USE    branch fix/aircore-live-when-driving: back to LIVE when fresh, non-simulated data shows the engine
//             running or the car moving (carInUse(), the rule otaRefusal() already used).

enum AcMode { LIVE, TARGET, SWEEP }
enum AcPolicy { AC_NONE, HUB_LOST, IN_USE }
event eAcData : bool;               // a data packet from the hub; payload = engine running / car moving
event eAcModeCmd : AcMode;          // test mode from the hub's page
event eAcStep;                      // time passes, needle updated
event eNeedle : (inUse: bool, fromLiveData: bool, atRest: bool);
event eTestModeEnded : bool;        // announced when a test mode is ended automatically; payload = car was in use

machine Aircore {
  var mode: AcMode; var stepsSinceRx: int; var everRx: bool; var policy: AcPolicy; var lastInUse: bool;
  start state Run {
    entry (p: AcPolicy) { mode = LIVE; stepsSinceRx = 0; everRx = false; policy = p; }
    on eAcData do (inUse: bool) { stepsSinceRx = 0; everRx = true; lastInUse = inUse; }
    on eAcModeCmd do (m: AcMode) { mode = m; }
    on eAcStep do {
      var heard: bool; var inUseNow: bool;
      stepsSinceRx = stepsSinceRx + 1;
      heard = everRx && stepsSinceRx < 3;            // s_lastRx && now - s_lastRx < LOST_MS
      inUseNow = heard && lastInUse;                  // what fresh data says about the car
      if (mode != LIVE) {
        if (policy == HUB_LOST && (!everRx || stepsSinceRx >= 10)) { mode = LIVE; announce eTestModeEnded, inUseNow; }
        if (policy == IN_USE && inUseNow) { mode = LIVE; announce eTestModeEnded, inUseNow; }   // carInUse()
      }
      if (mode == LIVE) {
        announce eNeedle, (inUse = inUseNow, fromLiveData = heard, atRest = !heard);
      } else {
        announce eNeedle, (inUse = inUseNow, fromLiveData = false, atRest = false);
      }
    }
  }
}
