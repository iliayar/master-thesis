/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025. All rights reserved.
 * This source file is part of the Cangjie project, licensed under Apache-2.0
 * with Runtime Library Exception.
 *
 * See https://cangjie-lang.cn/pages/LICENSE for license information.
 */

/**
 * @file
 *
 * This file defines ArrayDeque and related classes.
 */
package std.collection

import formal.*

// FormalCangjie trial of std.collection.ArrayDeque, runtime 1e426a3198a4.
// The executable code below is upstream, including the failing copy in grow.
// Replay: python3 experiments/stdlib/deque/replay.py /path/to/cangjie_runtime
// Ghost Int/Seq use mathematical arithmetic. arraySlots(a) owns all slots;
// snapshot(a) reads them in index order. Array allocation and bulk copy are
// library primitives; the trial does not verify their native implementations.
// Silicon checks size/ring arithmetic, grow and reserve. The other annotations
// state client-facing contracts, not checked bodies; the iterator is unverified.

public class ArrayDeque<T> <: Deque<T> {
    // The array used to store the elements of the queue.
    var _data: Array<T>

    // The default capacity of the array.
    private static const DEFAULT_CAPACITY: Int64 = 8

    protected var _version: Int64 = 0

    var _head: Int64 = 0
    var _tail: Int64 = 0

    @Ghost
    func bumped(v: Int): Int { if (v == Int64.Max) { Int64.Min } else { v + 1 } }

    @Predicate
    func ring(xs: Seq<T>, cap: Int, v: Int, full: Bool) {
        acc(_head) && acc(_tail) && acc(_version) && acc(_data) && arraySlots(_data) &&
        cap == _data.size && cap >= 8 && v == _version &&
        0 <= _head && _head < cap && 0 <= _tail && _tail < cap &&
        (!full || _head == _tail) &&
        xs == (if (!full && _head <= _tail) { snapshot(_data)[_head.._tail] }
               else { concat(snapshot(_data)[_head..cap], snapshot(_data)[0.._tail]) })
    }

    @Ensures[ring([], 8, 0, false)]
    public init() {
        _data = Array<T>(DEFAULT_CAPACITY, repeat: unsafe { zeroValue<T>() })
    }

    @Requires[capacity >= 0]
    @Ensures[ring([], max(8, capacity), 0, false)]
    public init(capacity: Int64) {
        if (capacity < 0) {
            throw IllegalArgumentException("Invalid capacity '${capacity}': expected a non-negative value.")
        }
        let cap = if (capacity < DEFAULT_CAPACITY) {
            DEFAULT_CAPACITY
        } else {
            capacity
        }
        _data = Array<T>(cap, repeat: unsafe { zeroValue<T>() })
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && result == xs.size]
    public prop size: Int64 {
        get() {
            if (_head > _tail) {
                return _data.size - _head + _tail
            }
            return _tail - _head
        }
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && result == (if (xs.size == 0) { None } else { Some(xs[0]) })]
    public prop first: ?T {
        get() {
            if (_head == _tail) {
                return None
            }
            return unsafe { _data.getUnchecked(_head) }
        }
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && result == (if (xs.size == 0) { None } else { Some(xs[xs.size - 1]) })]
    public prop last: ?T {
        get() {
            if (_head == _tail) {
                return None
            }
            if (_tail == 0) {
                return unsafe { _data.getUnchecked(_data.size - 1) }
            }
            return unsafe { _data.getUnchecked(_tail - 1) }
        }
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && result == cap]
    public prop capacity: Int64 {
        get() {
            return _data.size
        }
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && result == (xs.size == 0)]
    public func isEmpty(): Bool {
        return _head == _tail
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false) && (xs.size + 1 < cap || cap + cap / 2 <= Int64.Max)]
    @Ensures[exists k: Int :: ring([element] ++ xs, k, bumped(v), false)]
    @OverflowWrapping
    public func addFirst(element: T): Unit {
        _head = if (_head == 0) {
            _data.size - 1
        } else {
            _head - 1
        }
        _data[_head] = element
        if (_head == _tail) {
            grow(_data.size + 1, full: true)
        }
        incModCount()
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false) && (xs.size + 1 < cap || cap + cap / 2 <= Int64.Max)]
    @Ensures[exists k: Int :: ring(xs ++ [element], k, bumped(v), false)]
    @OverflowWrapping
    public func addLast(element: T): Unit {
        _data[_tail] = element
        _tail = if (_tail == _data.size - 1) {
            0
        } else {
            _tail + 1
        }

        if (_tail == _head) {
            grow(_data.size + 1, full: true)
        }
        incModCount()
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[if (xs.size == 0) { ring(xs, cap, v, false) && result == None } else { ring(xs[1..xs.size], cap, bumped(v), false) && result == Some(xs[0]) }]
    @OverflowWrapping
    public func removeFirst(): ?T {
        if (_head == _tail) {
            return None
        }
        let res = unsafe { _data.getUnchecked(_head) }
        unsafe { _data.setUnchecked(_head, zeroValue<T>()) }

        _head = if (_head == _data.size - 1) {
            0
        } else {
            _head + 1
        }

        incModCount()
        return res
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[if (xs.size == 0) { ring(xs, cap, v, false) && result == None } else { ring(xs[0..xs.size-1], cap, bumped(v), false) && result == Some(xs[xs.size-1]) }]
    @OverflowWrapping
    public func removeLast(): ?T {
        if (_head == _tail) {
            return None
        }

        _tail = if (_tail == 0) {
            _data.size - 1
        } else {
            _tail - 1
        }

        let res = unsafe { _data.getUnchecked(_tail) }
        unsafe { _data.setUnchecked(_tail, zeroValue<T>()) }
        incModCount()
        return res
    }

    // At insertion, head == tail can mean transiently FULL, not empty.
    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, full) && cap < minCapacity && cap + cap / 2 <= Int64.Max]
    @Ensures[ring(xs, max(minCapacity, cap + cap / 2), v, false)]
    private func grow(minCapacity: Int64, full!: Bool = false): Unit {
        let oldCapacity: Int64 = _data.size
        var newCapacity: Int64 = oldCapacity + (oldCapacity >> 1)
        if (newCapacity < minCapacity) {
            newCapacity = minCapacity
        }
        let newArr: Array<T> = Array<T>(newCapacity, repeat: unsafe { zeroValue<T>() })
        let newSize: Int64 = if (full) {
            _data.size
        } else {
            size
        }

        if (_head < _tail) {
            _data.copyTo(newArr, 0, _head, _tail - _head)
        } else if (newSize != 0) {
            let count = _data.size - _head
            _data.copyTo(newArr, _head, 0, count)
            _data.copyTo(newArr, 0, count, _tail)
        }
        _head = 0
        _tail = newSize
        _data = newArr
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring(xs, cap, v, false) && arraySlots(result) && snapshot(result) == xs]
    @OverflowWrapping
    public func toArray(): Array<T> {
        if (_head <= _tail) {
            return _data[_head.._tail].clone()
        }
        let newArr = Array<T>(size, repeat: unsafe { zeroValue<T>() })
        let length = _data.size - _head
        _data.copyTo(newArr, _head, 0, length)
        _data.copyTo(newArr, 0, length, _tail)
        return newArr
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false)]
    @Ensures[ring([], cap, bumped(v), false)]
    @OverflowWrapping
    public func clear(): Unit {
        while (_head != _tail) {
            unsafe { _data.setUnchecked(_head, zeroValue<T>()) }
            _head = if (_head == _data.size - 1) {
                0
            } else {
                _head + 1
            }
        }
        _head = 0
        _tail = 0
        incModCount()
    }

    @Given[xs: Seq<T>, cap: Int, v: Int]
    @Requires[ring(xs, cap, v, false) && (additional <= cap - xs.size || (xs.size + additional <= Int64.Max && cap + cap / 2 <= Int64.Max))]
    @Ensures[if (additional <= cap - xs.size) { ring(xs, cap, v, false) } else { ring(xs, max(xs.size + additional, cap + cap / 2), bumped(v), false) }]
    public func reserve(additional: Int64): Unit {
        let free = _data.size - size
        if (additional <= free) {
            return
        }
        grow(size + additional)
        incModCount()
    }

    @Frozen
    public func iterator(): Iterator<T> {
        return ArrayDequeIterator<T>(this)
    }

    @OverflowWrapping
    private func incModCount(): Unit {
        _version++
    }
}

private class ArrayDequeIterator<T> <: Iterator<T> {
    private var myData: ArrayDeque<T>
    private var myIndex: Int64
    private let lockVersion: Int64

    init(data: ArrayDeque<T>) {
        myData = data
        lockVersion = data._version
        myIndex = data._head
    }

    @Frozen
    public func next(): ?T {
        if (myData._version != lockVersion) {
            throw ConcurrentModificationException()
        }
        if (myIndex == myData._tail) {
            return None
        }
        let res = unsafe { myData._data.getUnchecked(myIndex) }
        myIndex = if (myIndex == myData._data.size - 1) {
            0
        } else {
            myIndex + 1
        }
        return res
    }
}

extend<T> ArrayDeque<T> <: ToString where T <: ToString {
    public func toString(): String {
        return collectionToString<ArrayDeque<T>, T>(this)
    }
}
