# ProjectLars

[![Lars Dashboard](https://github.com/jensdenbraber/ProjectLars/actions/workflows/todays-dashboard.yml/badge.svg)](https://github.com/jensdenbraber/ProjectLars/actions/workflows/todays-dashboard.yml)
[![Lars Dashboard Development](https://github.com/jensdenbraber/ProjectLars/actions/workflows/todays-dashboard.yml/badge.svg?branch=dev)](https://github.com/jensdenbraber/ProjectLars/actions/workflows/todays-dashboard.yml)

All the software for camper Lars, in one repo: the Dashboard, the programs on its Pi and the image they're built into, the firmware in its Sensors, and the MQTT contract between them. The words used are in [GLOSSARY.md](GLOSSARY.md), and the decisions in [docs/adr/](docs/adr/).

## Folders

- [`docs/`](docs/): the ADRs, and the docs for agents working in this repo.
- [`firmware/`](firmware/): the firmware in the Sensors, built in CI from the contract and the placeholder secrets.
- [`pi/`](pi/): the Pi's image, and the files pushed to it.
- [`protocol/`](protocol/): the MQTT contract, with its fixtures and checks.
- [`src/`](src/) and [`public/`](public/): today's Dashboard, a Create React App, until the fresh Dashboard replaces it.

Lars's secrets go in `secrets.env` at the root, a filled-in copy of [`secrets.example.env`](secrets.example.env) that's never committed.


# Getting Started with Create React App

This project was bootstrapped with [Create React App](https://github.com/facebook/create-react-app).

## Available Scripts

In the project directory, you can run:

### `npm start`

Runs the app in the development mode.\
Open [http://localhost:3000](http://localhost:3000) to view it in the browser.

The page will reload if you make edits.\
You will also see any lint errors in the console.

### `npm test`

Launches the test runner in the interactive watch mode.\
See the section about [running tests](https://facebook.github.io/create-react-app/docs/running-tests) for more information.

### `npm run build`

Builds the app for production to the `build` folder.\
It correctly bundles React in production mode and optimizes the build for the best performance.

The build is minified and the filenames include the hashes.\
Your app is ready to be deployed!

See the section about [deployment](https://facebook.github.io/create-react-app/docs/deployment) for more information.

### `npm run eject`

**Note: this is a one-way operation. Once you `eject`, you can’t go back!**

If you aren’t satisfied with the build tool and configuration choices, you can `eject` at any time. This command will remove the single build dependency from your project.

Instead, it will copy all the configuration files and the transitive dependencies (webpack, Babel, ESLint, etc) right into your project so you have full control over them. All of the commands except `eject` will still work, but they will point to the copied scripts so you can tweak them. At this point you’re on your own.

You don’t have to ever use `eject`. The curated feature set is suitable for small and middle deployments, and you shouldn’t feel obligated to use this feature. However we understand that this tool wouldn’t be useful if you couldn’t customize it when you are ready for it.

## Learn More

You can learn more in the [Create React App documentation](https://facebook.github.io/create-react-app/docs/getting-started).

To learn React, check out the [React documentation](https://reactjs.org/).

### Code Splitting

This section has moved here: [https://facebook.github.io/create-react-app/docs/code-splitting](https://facebook.github.io/create-react-app/docs/code-splitting)

### Analyzing the Bundle Size

This section has moved here: [https://facebook.github.io/create-react-app/docs/analyzing-the-bundle-size](https://facebook.github.io/create-react-app/docs/analyzing-the-bundle-size)

### Making a Progressive Web App

This section has moved here: [https://facebook.github.io/create-react-app/docs/making-a-progressive-web-app](https://facebook.github.io/create-react-app/docs/making-a-progressive-web-app)

### Advanced Configuration

This section has moved here: [https://facebook.github.io/create-react-app/docs/advanced-configuration](https://facebook.github.io/create-react-app/docs/advanced-configuration)

### Deployment

This section has moved here: [https://facebook.github.io/create-react-app/docs/deployment](https://facebook.github.io/create-react-app/docs/deployment)

### `npm run build` fails to minify

This section has moved here: [https://facebook.github.io/create-react-app/docs/troubleshooting#npm-run-build-fails-to-minify](https://facebook.github.io/create-react-app/docs/troubleshooting#npm-run-build-fails-to-minify)
