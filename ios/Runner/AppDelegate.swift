import UIKit
import Flutter
import HealthKit
import CoreLocation

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

@objc(SceneDelegate)
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  private let healthStore = HKHealthStore()
  private var healthChannelRegistered = false

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    if window == nil {
      let storyboard = UIStoryboard(name: "Main", bundle: nil)
      if let flutterVC = storyboard.instantiateInitialViewController() as? FlutterViewController {
        let newWindow = UIWindow(windowScene: windowScene)
        newWindow.rootViewController = flutterVC
        newWindow.makeKeyAndVisible()
        window = newWindow
      }
    }
    if let appDelegate = UIApplication.shared.delegate as? FlutterAppDelegate {
      appDelegate.window = window
    }
    if let flutterVC = window?.rootViewController as? FlutterViewController {
      GeneratedPluginRegistrant.register(with: flutterVC)
      registerHealthKitChannel(with: flutterVC)
    }
    if let url = connectionOptions.urlContexts.first?.url {
      (UIApplication.shared.delegate as? FlutterAppDelegate)?.application(
        UIApplication.shared,
        open: url,
        options: [:]
      )
    }
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    guard let url = URLContexts.first?.url else { return }
    (UIApplication.shared.delegate as? FlutterAppDelegate)?.application(
      UIApplication.shared,
      open: url,
      options: [:]
    )
  }

  private func registerHealthKitChannel(with controller: FlutterViewController) {
    if healthChannelRegistered { return }
    healthChannelRegistered = true

    let channel = FlutterMethodChannel(
      name: "com.serkee.runningApp/healthkit",
      binaryMessenger: controller.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      if call.method == "fetchRunningWorkouts" {
        let args = call.arguments as? [String: Any]
        let days = args?["days"] as? Int ?? 90
        self.fetchRunningWorkouts(days: days, result: result)
      } else if call.method == "fetchWorkoutSplits" {
        let args = call.arguments as? [String: Any]
        let startMs = (args?["startMs"] as? NSNumber)?.int64Value ?? 0
        let durationSec = (args?["durationSec"] as? NSNumber)?.intValue ?? 0
        self.fetchWorkoutSplits(startMs: startMs, durationSec: durationSec, result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func fetchRunningWorkouts(days: Int, result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable() else {
      result(FlutterError(
        code: "UNAVAILABLE",
        message: "이 기기에서는 Apple 건강(HealthKit)을 사용할 수 없습니다.",
        details: nil
      ))
      return
    }

    var readTypes: Set<HKObjectType> = [
      HKObjectType.workoutType(),
      HKSeriesType.workoutRoute(),
    ]
    if let distType = HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning) {
      readTypes.insert(distType)
    }

    healthStore.requestAuthorization(toShare: nil, read: readTypes) { [weak self] success, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "AUTH_ERROR",
            message: error.localizedDescription,
            details: nil
          ))
        }
        return
      }
      guard success, let self = self else {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "AUTH_DENIED",
            message: "Apple 건강 접근 권한 요청이 완료되지 않았습니다.",
            details: nil
          ))
        }
        return
      }

      let now = Date()
      let startDate = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now.addingTimeInterval(-Double(days) * 86400)
      let predicate = HKQuery.predicateForSamples(withStart: startDate, end: now, options: .strictStartDate)
      let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

      let query = HKSampleQuery(
        sampleType: HKObjectType.workoutType(),
        predicate: predicate,
        limit: HKObjectQueryNoLimit,
        sortDescriptors: [sort]
      ) { _, samples, queryError in
        if let queryError = queryError {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "QUERY_ERROR",
              message: queryError.localizedDescription,
              details: nil
            ))
          }
          return
        }

        let workouts = (samples as? [HKWorkout]) ?? []
        var runs: [[String: Any]] = []

        for w in workouts {
          let isRun = (w.workoutActivityType == .running || w.workoutActivityType == .trackAndField)
          if !isRun { continue }

          let durationSec = Int(w.endDate.timeIntervalSince(w.startDate))
          if durationSec < 60 { continue }

          var distMeters = w.totalDistance?.doubleValue(for: .meter()) ?? 0.0
          if distMeters <= 0, #available(iOS 16.0, *),
             let distType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning),
             let stat = w.statistics(for: distType)?.sumQuantity() {
            distMeters = stat.doubleValue(for: .meter())
          }

          let isIndoor = (w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool) ?? false
          runs.append([
            "startMs": Int(w.startDate.timeIntervalSince1970 * 1000),
            "durationSec": durationSec,
            "distanceMeters": distMeters,
            "isIndoor": isIndoor,
            "sourceName": w.sourceRevision.source.name,
            "bundleId": w.sourceRevision.source.bundleIdentifier,
          ])
        }

        DispatchQueue.main.async {
          result([
            "totalWorkouts": workouts.count,
            "runs": runs,
          ])
        }
      }
      self.healthStore.execute(query)
    }
  }

  private func fetchWorkoutSplits(startMs: Int64, durationSec: Int, result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable(),
          startMs > 0,
          durationSec > 0 else {
      result([])
      return
    }

    let startDate = Date(timeIntervalSince1970: Double(startMs) / 1000.0)
    let endDate = startDate.addingTimeInterval(Double(durationSec))
    let searchStart = startDate.addingTimeInterval(-15)
    let searchEnd = startDate.addingTimeInterval(15)
    let workoutPredicate = HKQuery.predicateForSamples(withStart: searchStart, end: searchEnd, options: [])

    let workoutQuery = HKSampleQuery(
      sampleType: HKObjectType.workoutType(),
      predicate: workoutPredicate,
      limit: 10,
      sortDescriptors: nil
    ) { [weak self] _, samples, _ in
      guard let self = self else { return }
      let workouts = (samples as? [HKWorkout]) ?? []
      let matchedWorkout = workouts.min(by: {
        abs($0.startDate.timeIntervalSince(startDate)) < abs($1.startDate.timeIntervalSince(startDate))
      })

      if let workout = matchedWorkout {
        let preferredBundleId = workout.sourceRevision.source.bundleIdentifier
        self.fetchRouteSplits(for: workout) { routeSplits in
          if !routeSplits.isEmpty {
            DispatchQueue.main.async { result(routeSplits) }
            return
          }
          self.fetchDistanceSampleSplits(
            startDate: workout.startDate,
            endDate: workout.endDate,
            preferredBundleId: preferredBundleId
          ) { sampleSplits in
            DispatchQueue.main.async { result(sampleSplits) }
          }
        }
      } else {
        self.fetchDistanceSampleSplits(
          startDate: startDate,
          endDate: endDate,
          preferredBundleId: nil
        ) { sampleSplits in
          DispatchQueue.main.async { result(sampleSplits) }
        }
      }
    }
    self.healthStore.execute(workoutQuery)
  }

  private func fetchRouteSplits(for workout: HKWorkout, completion: @escaping ([[String: Any]]) -> Void) {
    let routePredicate = HKQuery.predicateForObjects(from: workout)
    let routeQuery = HKAnchoredObjectQuery(
      type: HKSeriesType.workoutRoute(),
      predicate: routePredicate,
      anchor: nil,
      limit: HKObjectQueryNoLimit
    ) { [weak self] _, samples, _, _, _ in
      guard let self = self,
            let routes = samples as? [HKWorkoutRoute],
            !routes.isEmpty else {
        completion([])
        return
      }

      var allLocations: [CLLocation] = []
      let group = DispatchGroup()
      let lock = NSLock()

      for route in routes {
        group.enter()
        let locQuery = HKWorkoutRouteQuery(route: route) { _, locationsOrNil, done, error in
          if error != nil {
            if done { group.leave() }
            return
          }
          if let locs = locationsOrNil {
            lock.lock()
            allLocations.append(contentsOf: locs)
            lock.unlock()
          }
          if done {
            group.leave()
          }
        }
        self.healthStore.execute(locQuery)
      }

      group.notify(queue: .global(qos: .userInitiated)) {
        completion(self.buildSplitsFromLocations(allLocations))
      }
    }
    self.healthStore.execute(routeQuery)
  }

  private func buildSplitsFromLocations(_ rawLocations: [CLLocation]) -> [[String: Any]] {
    let locations = rawLocations.sorted { $0.timestamp < $1.timestamp }
    guard locations.count >= 2 else { return [] }

    var splits: [[String: Any]] = []
    var bucketDist = 0.0
    var bucketDur = 0.0
    var cumulativeArrivalSec = 0.0
    var splitIndex = 1

    for i in 1..<locations.count {
      let prev = locations[i - 1]
      let curr = locations[i]
      var remDist = curr.distance(from: prev)
      var remDur = curr.timestamp.timeIntervalSince(prev.timestamp)
      if remDist <= 0 || remDur <= 0 { continue }
      if remDist / remDur > 15.0 { continue }

      while bucketDist + remDist >= 1000.0 {
        let needed = 1000.0 - bucketDist
        let ratio = min(1.0, max(0.0, needed / remDist))
        let usedDur = remDur * ratio
        let splitDur = bucketDur + usedDur
        cumulativeArrivalSec += splitDur
        splits.append([
          "km": splitIndex,
          "distanceMeters": 1000.0,
          "durationSec": splitDur,
          "arrivalSec": cumulativeArrivalSec,
        ])
        splitIndex += 1
        bucketDist = 0.0
        bucketDur = 0.0
        remDist -= needed
        remDur -= usedDur
      }
      bucketDist += remDist
      bucketDur += remDur
    }

    if bucketDist >= 50.0 && bucketDur > 0 {
      cumulativeArrivalSec += bucketDur
      splits.append([
        "km": splitIndex,
        "distanceMeters": bucketDist,
        "durationSec": bucketDur,
        "arrivalSec": cumulativeArrivalSec,
      ])
    }
    return splits.count >= 2 ? splits : []
  }

  private func fetchDistanceSampleSplits(
    startDate: Date,
    endDate: Date,
    preferredBundleId: String?,
    completion: @escaping ([[String: Any]]) -> Void
  ) {
    guard let distType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) else {
      completion([])
      return
    }
    let queryStart = startDate.addingTimeInterval(-5)
    let queryEnd = endDate.addingTimeInterval(5)
    let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: queryEnd, options: [])
    let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

    let query = HKSampleQuery(
      sampleType: distType,
      predicate: predicate,
      limit: HKObjectQueryNoLimit,
      sortDescriptors: [sort]
    ) { _, samples, error in
      if error != nil {
        completion([])
        return
      }

      let qtySamples = (samples as? [HKQuantitySample]) ?? []
      if qtySamples.count <= 1 {
        completion([])
        return
      }

      var grouped: [String: [HKQuantitySample]] = [:]
      for s in qtySamples {
        let bid = s.sourceRevision.source.bundleIdentifier
        grouped[bid, default: []].append(s)
      }

      var chosenSamples: [HKQuantitySample] = []
      if let pref = preferredBundleId,
         let prefSamples = grouped[pref],
         prefSamples.count >= 2 {
        chosenSamples = prefSamples
      } else if let garminEntry = grouped.first(where: { $0.key.lowercased().contains("garmin") && $0.value.count >= 2 }) {
        chosenSamples = garminEntry.value
      } else if let stravaEntry = grouped.first(where: { $0.key.lowercased().contains("strava") && $0.value.count >= 2 }) {
        chosenSamples = stravaEntry.value
      } else if let bestEntry = grouped.max(by: { $0.value.count < $1.value.count }), bestEntry.value.count >= 2 {
        chosenSamples = bestEntry.value
      }

      if chosenSamples.count <= 1 {
        completion([])
        return
      }

      // 중복 샘플 제거 및 시간순 정렬
      var seenKeys = Set<String>()
      var orderedSamples: [HKQuantitySample] = []
      for s in chosenSamples.sorted(by: { $0.startDate < $1.startDate }) {
        let key = "\(Int(s.startDate.timeIntervalSince1970 * 1000))_\(Int(s.endDate.timeIntervalSince1970 * 1000))"
        if seenKeys.insert(key).inserted {
          orderedSamples.append(s)
        }
      }

      if orderedSamples.count <= 1 {
        completion([])
        return
      }

      var splits: [[String: Any]] = []
      var bucketDist = 0.0
      var bucketDur = 0.0
      var cumulativeArrivalSec = 0.0
      var splitIndex = 1

      for s in orderedSamples {
        var remDist = s.quantity.doubleValue(for: .meter())
        var remDur = s.endDate.timeIntervalSince(s.startDate)
        if remDist <= 0 || remDur <= 0 { continue }

        while bucketDist + remDist >= 1000.0 {
          let needed = 1000.0 - bucketDist
          let ratio = min(1.0, max(0.0, needed / remDist))
          let usedDur = remDur * ratio
          let totalSplitDur = bucketDur + usedDur
          cumulativeArrivalSec += totalSplitDur

          splits.append([
            "km": splitIndex,
            "distanceMeters": 1000.0,
            "durationSec": totalSplitDur,
            "arrivalSec": cumulativeArrivalSec,
          ])
          splitIndex += 1
          bucketDist = 0.0
          bucketDur = 0.0
          remDist -= needed
          remDur -= usedDur
        }

        bucketDist += remDist
        bucketDur += remDur
      }

      if bucketDist >= 50.0 && bucketDur > 0 {
        cumulativeArrivalSec += bucketDur
        splits.append([
          "km": splitIndex,
          "distanceMeters": bucketDist,
          "durationSec": bucketDur,
          "arrivalSec": cumulativeArrivalSec,
        ])
      }

      completion(splits.count >= 2 ? splits : [])
    }
    self.healthStore.execute(query)
  }
}
