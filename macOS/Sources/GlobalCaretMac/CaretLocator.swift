import AppKit
import ApplicationServices

struct CaretPosition: Equatable {
    let x: CGFloat
    let y: CGFloat
    let height: CGFloat
}

/// Reads geometry only. It never reads the text or selected text value.
struct CaretSample {
    let position: CaretPosition
    let field: AXUIElement
    let offset: Int
    let count: Int?
}

final class CaretLocator {
    func locate(expectedPID: pid_t) -> CaretSample? {
        guard AXIsProcessTrusted() else { return nil }

        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        var focusedValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedValue) == .success,
              let focusedValue,
              CFGetTypeID(focusedValue) == AXUIElementGetTypeID() else { return nil }
        let focused = focusedValue as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, 0.2)

        var actualPID: pid_t = 0
        guard AXUIElementGetPid(focused, &actualPID) == .success,
              actualPID == expectedPID else { return nil }
        guard isSafeTextControl(focused) else { return nil }

        var selectedValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &selectedValue) == .success,
              let selectedValue,
              CFGetTypeID(selectedValue) == AXValueGetTypeID() else { return nil }
        let selected = selectedValue as! AXValue
        guard AXValueGetType(selected) == .cfRange else { return nil }
        var selectedRange = CFRange(location: 0, length: 0)
        guard AXValueGetValue(selected, .cfRange, &selectedRange),
              selectedRange.length == 0,
              selectedRange.location >= 0,
              let parameter = AXValueCreate(.cfRange, &selectedRange) else { return nil }

        var boundsValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            focused, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &boundsValue
        ) == .success,
              let boundsValue,
              CFGetTypeID(boundsValue) == AXValueGetTypeID() else { return nil }
        let bounds = boundsValue as! AXValue
        guard AXValueGetType(bounds) == .cgRect else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds, .cgRect, &rect),
              rect.minX.isFinite, rect.minY.isFinite,
              rect.height > 3, rect.height < 200,
              rect.width >= 0, rect.width < 100 else { return nil }

        // Convert to AppKit coordinates on the main thread in AppController.
        var length: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(focused, kAXNumberOfCharactersAttribute as CFString, &length)
        let count = status == .success ? (length as? NSNumber)?.intValue : nil
        return CaretSample(position: CaretPosition(x: rect.minX, y: rect.minY, height: rect.height),
                           field: focused, offset: selectedRange.location, count: count)
    }

    private func isSafeTextControl(_ element: AXUIElement) -> Bool {
        var roleValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue) == .success,
              let role = roleValue as? String,
              role == (kAXTextFieldRole as String) || role == (kAXTextAreaRole as String) else { return false }

        // A secure field may expose an editor child. Check its immediate parent too.
        var current: AXUIElement = element
        for depth in 0..<2 {
            var subroleValue: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(current, kAXSubroleAttribute as CFString, &subroleValue)
            if result == .success {
                guard let subrole = subroleValue as? String else { return false }
                if subrole == (kAXSecureTextFieldSubrole as String) { return false }
            } else if result != .noValue && result != .attributeUnsupported {
                return false
            }
            if depth == 0 {
                var parentValue: CFTypeRef?
                guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parentValue) == .success,
                      let parentValue,
                      CFGetTypeID(parentValue) == AXUIElementGetTypeID() else { return false }
                current = parentValue as! AXUIElement
                AXUIElementSetMessagingTimeout(current, 0.2)
            }
        }
        return true
    }
}
