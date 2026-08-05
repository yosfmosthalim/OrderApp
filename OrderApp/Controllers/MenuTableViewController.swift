import UIKit

@MainActor
class MenuTableViewController: UITableViewController {

    /// Set by CategoryTableViewController before this controller is presented.
    var category: String = ""
    let menuController = MenuController.shared
    var menuItems = [MenuItem]()

    init?(coder: NSCoder, category: String) {
        self.category = category
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = category.capitalized

        Task {
            do {
                self.menuItems = try await menuController.fetchMenuItems(forCategory: category)
                updateUI(with: self.menuItems)
            } catch {
                displayError(error, title: "Failed to Fetch Menu Items for \(category)")
            }
        }
    }

    func updateUI(with menuItems: [MenuItem]) {
        self.menuItems = menuItems
        tableView.reloadData()
    }

    func displayError(_ error: Error, title: String) {
        guard viewIfLoaded?.window != nil else { return }

        let alert = UIAlertController(
            title: title,
            message: error.localizedDescription,
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(
            title: "Dismiss",
            style: .default
        ))

        present(alert, animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView,
                            numberOfRowsInSection section: Int) -> Int {
        return menuItems.count
    }

    override func tableView(_ tableView: UITableView,
                            cellForRowAt indexPath: IndexPath) -> UITableViewCell {

        let cell = tableView.dequeueReusableCell(withIdentifier: "MenuItem", for: indexPath)
        configure(cell, forItemAt: indexPath)
        return cell
    }
    func configure(_ cell: UITableViewCell, forItemAt indexPath: IndexPath) {
        let menuItem = menuItems[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = menuItem.name
        content.secondaryText = menuItem.price.formatted(.currency(code: "USD"))
        content.image = UIImage(systemName: "photo.on.rectangle")
        content.imageProperties.maximumSize = CGSize(width: 60, height: 60)
        content.imageProperties.cornerRadius = 8

        cell.contentConfiguration = content

        Task {
            guard let image = try? await menuController
                .fetchImage(from: menuItem.imageURL) else { return }

            // The cell may have been recycled for a different row while the
            // image was downloading.
            guard let currentIndexPath = self.tableView.indexPath(for: cell),
                  currentIndexPath == indexPath else { return }

            var updated = content
            updated.image = image
            cell.contentConfiguration = updated
        }
    }
    // MARK: - Navigation

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        guard let detailViewController = segue.destination as? MenuItemDetailViewController else {
            return
        }

        guard let cell = sender as? UITableViewCell,
              let indexPath = tableView.indexPath(for: cell),
              indexPath.row < menuItems.count else {
            return
        }

        detailViewController.menuItem = menuItems[indexPath.row]
    }
}
