// Joystick measurement (macOS): each axis' jitter, centre offset, range and a suggested dead zone, in the device's own
// raw steps, before Godot / SDL scale them. It only listens: it sends the joystick nothing. probe.gd shows what Godot
// reports.
//   swift tools/joyprobe/measure.swift
import Foundation
import IOKit.hid

let restSeconds = 5.0
let sweepSeconds = 15.0
let margin = 0.01  // added to the suggested dead zone: 1 % of the half range
let movedShare = 0.1  // an axis that covers more of its range than this "at rest" was moved

let names = [
    0x30: "X (roll)", 0x31: "Y (pitch)", 0x32: "Z (throttle)", 0x33: "Rx", 0x34: "Ry", 0x35: "Rz (twist)",
    0x36: "Slider (rocker)",
]
let throttle = 0x32  // no spring: it has no centre to measure

func fail(_ why: String) -> Never {
    print(why)
    exit(1)
}

func pad(_ s: String, _ width: Int) -> String { s.padding(toLength: width, withPad: " ", startingAt: 0) }

struct Axis {
    let element: IOHIDElement
    let usage: Int
    let lo: Int
    let hi: Int
    var name: String { names[usage] ?? "usage \(usage)" }
    var centre: Double { Double(lo + hi) / 2 }
    var half: Double { Double(hi - lo) / 2 }
    func moved(_ v: [Int]) -> Bool {
        guard let a = v.min(), let b = v.max() else { return false }
        return Double(b - a) > movedShare * Double(hi - lo)
    }
}

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(
    manager, [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Joystick] as CFDictionary)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
guard opened == kIOReturnSuccess else { fail("cannot open the joystick (IOKit error \(String(opened, radix: 16)))") }
guard let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else { fail("no joystick found") }

let elements = IOHIDDeviceCopyMatchingElements(device, nil, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] ?? []
let axes = elements.filter {
    IOHIDElementGetUsagePage($0) == UInt32(kHIDPage_GenericDesktop) && (0x30...0x36).contains(IOHIDElementGetUsage($0))
        && IOHIDElementGetLogicalMax($0) > IOHIDElementGetLogicalMin($0)
}.map {
    Axis(
        element: $0, usage: Int(IOHIDElementGetUsage($0)), lo: IOHIDElementGetLogicalMin($0),
        hi: IOHIDElementGetLogicalMax($0))
}.sorted { $0.usage < $1.usage }
guard !axes.isEmpty else { fail("the joystick has no axes") }

/// Every axis' samples over `seconds`, about 500 a second. A value with no time stamp is skipped: no report came yet.
func sample(_ seconds: Double) -> [[Int]] {
    var out = [[Int]](repeating: [], count: axes.count)
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        for (i, a) in axes.enumerated() {
            let box = UnsafeMutablePointer<Unmanaged<IOHIDValue>>.allocate(capacity: 1)
            defer { box.deallocate() }
            guard IOHIDDeviceGetValue(device, a.element, box) == kIOReturnSuccess else { continue }
            let v = box.pointee.takeUnretainedValue()
            if IOHIDValueGetTimeStamp(v) != 0 { out[i].append(IOHIDValueGetIntegerValue(v)) }
        }
    }
    return out
}

func ask(_ text: String) {
    print("\n\(text)\nPress Enter to start.", terminator: " ")
    fflush(stdout)
    _ = readLine()
}

/// The smallest step between two values seen, and the nearest value seen on each side of the rest value: a wide gap there
/// after a slow move through the centre is a dead zone inside the joystick.
func steps(_ v: [Int], rest: Int?) -> (smallest: Int?, below: Int?, above: Int?) {
    let seen = Set(v).sorted()
    let smallest = zip(seen, seen.dropFirst()).map { $1 - $0 }.min()
    guard let rest else { return (smallest, nil, nil) }
    return (smallest, seen.last { $0 < rest }, seen.first { $0 > rest })
}
assert(steps([512, 540, 500, 544, 512], rest: 512) == (4, 500, 540))
assert(steps([7, 7], rest: 7) == (nil, nil, nil))

func rest(_ title: String, _ s: [[Int]]) {
    print("\n\(title)")
    print(pad("axis", 18) + pad("raw min..max", 16) + pad("jitter (steps)", 17) + "average off centre")
    for (a, v) in zip(axes, s) {
        guard let lo = v.min(), let hi = v.max() else {
            print(pad(a.name, 18) + "no reports")
            continue
        }
        if a.moved(v) {
            print(pad(a.name, 18) + pad("\(lo)..\(hi)", 16) + "moved: not at rest, run the script again")
            continue
        }
        let off = (Double(v.reduce(0, +)) / Double(v.count) - a.centre) / a.half * 100
        let offText = a.usage == throttle ? "- (no centre)" : String(format: "%+.1f %%", off)
        print(pad(a.name, 18) + pad("\(lo)..\(hi)", 16) + pad("\(hi - lo)", 17) + offText)
    }
}

let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "joystick"
print("\(product): \(axes.count) axes")
ask("1 of 3: take your hands off the stick and the throttle for \(Int(restSeconds)) seconds.")
let rest1 = sample(restSeconds)
rest("At rest", rest1)

ask("2 of 3: for \(Int(sweepSeconds)) seconds, move every axis slowly from end to end: stick, twist, throttle, rocker.\nTo check one axis closely, spend all the time on it and creep through its centre.")
let sweep = sample(sweepSeconds)
print("\nRange (each axis read \(Int(Double(sweep.map(\.count).max() ?? 0) / sweepSeconds)) times a second)")
print(pad("axis", 18) + pad("reached", 16) + pad("possible", 16) + pad("values seen", 13) + pad("smallest step", 15)
        + "nearest to rest")
for ((a, v), r) in zip(zip(axes, sweep), rest1) {
    let st = steps(v, rest: a.usage == throttle ? nil : r.last)
    let near = a.usage == throttle ? "-" : "\(st.below.map(String.init) ?? "-") / \(st.above.map(String.init) ?? "-")"
    let reached = v.isEmpty ? "no reports" : "\(v.min()!)..\(v.max()!)"
    print(pad(a.name, 18) + pad(reached, 16) + pad("\(a.lo)..\(a.hi)", 16) + pad("\(Set(v).count)", 13)
            + pad(st.smallest.map(String.init) ?? "-", 15) + near)
}

ask("3 of 3: let go again for \(Int(restSeconds)) seconds. This shows how well each axis returns to its centre.")
let rest2 = sample(restSeconds)
rest("At rest again", rest2)

print("\nSuggested dead zone (the farthest rest reading from the centre + \(Int(margin * 100)) %)")
for (i, a) in axes.enumerated() where a.usage != throttle {
    if a.moved(rest1[i]) || a.moved(rest2[i]) {
        print(pad(a.name, 18) + "moved: run the script again")
        continue
    }
    let far = (rest1[i] + rest2[i]).map { abs(Double($0) - a.centre) / a.half }.max()
    print(pad(a.name, 18) + (far.map { String(format: "%.1f %%", ($0 + margin) * 100) } ?? "no reports"))
}
