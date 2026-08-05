//
//  catogery.swift
//  OrderApp
//
//  Created by Youssef on 04/08/2026.
//

import Foundation

// MARK: - Welcome
struct Categories : Codable {
    let categories: [String]
    
    enum CodingKeys: String, CodingKey {
        case categories = "categories"
    }
    
}
