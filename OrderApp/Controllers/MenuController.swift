import Foundation
import UIKit

// MARK: - Custom Errors
enum MenuControllerError: Error, LocalizedError {
    case categoriesNotFound
    case menuItemsNotFound
    case orderRequestFailed
    case imageNotFound

    var errorDescription: String? {
        switch self {
        case .categoriesNotFound:
            return "The categories could not be loaded from the server."
        case .menuItemsNotFound:
            return "The menu items could not be loaded from the server."
        case .orderRequestFailed:
            return "The order could not be submitted. Please try again."
        case .imageNotFound:
            return "The image could not be loaded from the server."
        }
    }
}

// MARK: - Controller Class
class MenuController {
    
    /// Posted whenever the order's contents change.
    static let orderUpdatedNotification =
        Notification.Name("MenuController.orderUpdated")

    // Shared order storage
    var order: [MenuItem] = [] {
        didSet {
            NotificationCenter.default.post(
                name: MenuController.orderUpdatedNotification,
                object: nil
            )
        }
    }

    static let shared = MenuController()

     
    
    typealias MinutesToPrepare = Int
    
    // Explicitly unwrapped or non-optional URL
    let baseURL = URL(string: "http://localhost:8080/")!
    
    /// Fetches category strings
    func fetchCategories() async throws -> [String] {
        let categoriesURL = baseURL.appendingPathComponent("categories")
        let (data, response) = try await URLSession.shared.data(from: categoriesURL)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw MenuControllerError.categoriesNotFound
        }
        
        let decoder = JSONDecoder()
        let categoriesResponse = try decoder.decode(CategoriesResponse.self, from: data)
        return categoriesResponse.categories
    }
    
    /// Fetches items for a specific category
    func fetchMenuItems(forCategory categoryName: String) async throws -> [MenuItem] {
        let initialMenuURL = baseURL.appendingPathComponent("menu")
        var components = URLComponents(url: initialMenuURL, resolvingAgainstBaseURL: true)!
        components.queryItems = [
            URLQueryItem(name: "category", value: categoryName)
        ]
        
        guard let menuURL = components.url else {
            throw MenuControllerError.menuItemsNotFound
        }
        
        let (data, response) = try await URLSession.shared.data(from: menuURL)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw MenuControllerError.menuItemsNotFound
        }
        
        let decoder = JSONDecoder()
        let menuResponse = try decoder.decode(MenuResponse.self, from: data)
        return menuResponse.items
    }
    
    /// Submits order menu IDs to server
    func submitOrder(forMenuIDs menuIDs: [Int]) async throws -> MinutesToPrepare {
        let orderURL = baseURL.appendingPathComponent("order")
        
        var request = URLRequest(url: orderURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let menuIdsDict = ["menuIds": menuIDs]
        let jsonEncoder = JSONEncoder()
        let jsonData = try? jsonEncoder.encode(menuIdsDict)
        request.httpBody = jsonData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw MenuControllerError.orderRequestFailed
        }
        
        let decoder = JSONDecoder()
        let orderResponse = try decoder.decode(OrderResponse.self, from: data)
        return orderResponse.prepTime
    }
    
    // MARK: - Images

    /// Decoded images keyed by URL, so scrolling back to a row or reopening a
    /// detail screen doesn't hit the network again.
    private var imageCache = NSCache<NSURL, UIImage>()

    func fetchImage(from url: URL) async throws -> UIImage {
        if let cached = imageCache.object(forKey: url as NSURL) {
            return cached
        }

        let (data, response) = try await URLSession.shared.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw MenuControllerError.imageNotFound
        }

        guard let image = UIImage(data: data) else {
            throw MenuControllerError.imageNotFound
        }

        imageCache.setObject(image, forKey: url as NSURL)
        return image
    }

    // MARK: - Order Management
    func addToOrder(_ item: MenuItem) {
        order.append(item)
    }
}

