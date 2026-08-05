//
//  OrderTableViewController.swift
//  OrderApp
//
//  Created by Youssef on 03/08/2026.
//

import UIKit

@MainActor
class OrderTableViewController: UITableViewController {

    private lazy var submitButton = UIBarButtonItem(
        title: "Submit",
        style: .done,
        target: self,
        action: #selector(submitTapped)
    )

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "My Order"
        navigationItem.leftBarButtonItem = editButtonItem
        navigationItem.rightBarButtonItem = submitButton

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(orderUpdated),
            name: MenuController.orderUpdatedNotification,
            object: nil
        )

        updateBadge()
        submitButton.isEnabled = !MenuController.shared.order.isEmpty
    }

    @objc func orderUpdated() {
        tableView.reloadData()
        updateBadge()
        submitButton.isEnabled = !MenuController.shared.order.isEmpty
    }

    // MARK: - Submitting

    @objc func submitTapped() {
        let order = MenuController.shared.order
        guard !order.isEmpty else { return }

        let total = order.reduce(0) { $0 + $1.price }

        let alert = UIAlertController(
            title: "Confirm Order",
            message: "You are about to submit your order with a total of "
                + total.formatted(.currency(code: "USD")),
            preferredStyle: .actionSheet
        )

        alert.addAction(UIAlertAction(title: "Submit", style: .default) { [weak self] _ in
            self?.uploadOrder()
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        // Required on iPad, where an action sheet must be anchored.
        alert.popoverPresentationController?.barButtonItem = submitButton

        present(alert, animated: true)
    }

    func uploadOrder() {
        let menuIDs = MenuController.shared.order.map { $0.id }

        submitButton.isEnabled = false

        Task {
            do {
                let minutesToPrepare = try await MenuController.shared
                    .submitOrder(forMenuIDs: menuIDs)
                displayConfirmation(minutesToPrepare: minutesToPrepare)
            } catch {
                displayError(error, title: "Order Submission Failed")
                submitButton.isEnabled = !MenuController.shared.order.isEmpty
            }
        }
    }

    func displayConfirmation(minutesToPrepare: Int) {
        let alert = UIAlertController(
            title: "Thank you!",
            message: "Your order will be ready in \(minutesToPrepare) minutes.",
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            // Clearing the order posts orderUpdated, which empties the table
            // and clears the tab badge.
            MenuController.shared.order.removeAll()
        })

        present(alert, animated: true)
    }

    func displayError(_ error: Error, title: String) {
        guard viewIfLoaded?.window != nil else { return }

        let alert = UIAlertController(
            title: title,
            message: error.localizedDescription,
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(title: "Dismiss", style: .default))
        present(alert, animated: true)
    }

    /// Shows the item count on the My Order tab. The tab item belongs to the
    /// enclosing navigation controller, not to this controller.
    func updateBadge() {
        let count = MenuController.shared.order.count
        let item = navigationController?.tabBarItem ?? tabBarItem
        item?.badgeValue = count > 0 ? "\(count)" : nil
    }

    // MARK: - Table view data source

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        // #warning Incomplete implementation, return the number of rows
        return MenuController.shared.order.count
    }

    override func tableView(_ tableView: UITableView,
                            cellForRowAt indexPath: IndexPath) -> UITableViewCell {

        let cell = tableView.dequeueReusableCell(withIdentifier: "MenuItem", for: indexPath)
        configure(cell, forItemAt: indexPath)
        return cell
    }
    func configure(_ cell: UITableViewCell, forItemAt indexPath: IndexPath) {
        let menuItem = MenuController.shared.order[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = menuItem.name
        content.secondaryText = menuItem.price.formatted(.currency(code: "USD"))
        content.image = UIImage(systemName: "photo.on.rectangle")
        content.imageProperties.maximumSize = CGSize(width: 60, height: 60)
        content.imageProperties.cornerRadius = 8

        cell.contentConfiguration = content

        Task {
            guard let image = try? await MenuController.shared
                .fetchImage(from: menuItem.imageURL) else { return }

            guard let currentIndexPath = self.tableView.indexPath(for: cell),
                  currentIndexPath == indexPath else { return }

            var updated = content
            updated.image = image
            cell.contentConfiguration = updated
        }
    }
    // MARK: - Editing

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return true
    }

    override func tableView(_ tableView: UITableView,
                            commit editingStyle: UITableViewCell.EditingStyle,
                            forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }

        // Removing from the order posts orderUpdated, which reloads the table
        // and refreshes the badge.
        MenuController.shared.order.remove(at: indexPath.row)
    }

    /*
    // Override to support rearranging the table view.
    override func tableView(_ tableView: UITableView, moveRowAt fromIndexPath: IndexPath, to: IndexPath) {

    }
    */

    /*
    // Override to support conditional rearranging of the table view.
    override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        // Return false if you do not want the item to be re-orderable.
        return true
    }
    */

    /*
    // MARK: - Navigation

    // In a storyboard-based application, you will often want to do a little preparation before navigation
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        // Get the new view controller using segue.destination.
        // Pass the selected object to the new view controller.
    }
    */

}
