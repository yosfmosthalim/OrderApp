//
//  order.swift
//  OrderApp
//
//  Created by Youssef on 04/08/2026.
//

import Foundation
struct Order: Codable {
    var menultems: [MenuItem]
    init(menuItems: [MenuItem] = []) {
        self.menultems = menuItems
    }
}
