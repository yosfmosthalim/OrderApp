import UIKit

@MainActor
class MenuItemDetailViewController: UIViewController {

    @IBOutlet weak var nameLabel: UILabel!
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var priceLabel: UILabel!
    @IBOutlet weak var detailTextLabel: UILabel!
    @IBOutlet weak var addToOrderButton: UIButton!

    /// Set by MenuTableViewController before this controller is presented.
    var menuItem: MenuItem?

    init?(coder: NSCoder, menuItem: MenuItem) {
        self.menuItem = menuItem
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }


    override func viewDidLoad() {
        super.viewDidLoad()
        updateUI()
    }

    func updateUI() {
        guard let menuItem = menuItem else { return }

        nameLabel.text = menuItem.name
        priceLabel.text = menuItem.price.formatted(.currency(code: "USD"))
        detailTextLabel.text = menuItem.detailText

        Task {
            if let image = try? await MenuController.shared
                .fetchImage(from: menuItem.imageURL) {
                imageView.image = image
            }
        }
    }
    @IBAction func addToOrderButtonTapped(_ sender: UIButton) {
        UIView.animate(
            withDuration: 0.5,
            delay: 0,
            usingSpringWithDamping: 0.7,
            initialSpringVelocity: 0.1,
            options: [],
            animations: {
                self.addToOrderButton.transform = CGAffineTransform(scaleX: 2.0, y: 2.0)
                self.addToOrderButton.transform = CGAffineTransform.identity
            },
            completion: nil
        )
        guard let menuItem = menuItem else { return }
        MenuController.shared.addToOrder(menuItem)

    }
}
