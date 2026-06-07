import * as AuthApi from '../api/AuthRequest.js';

export const logIn = (formData) => async (dispatch) => {
    dispatch({ type: 'AUTH_START' })
    try {
        const { data } = await AuthApi.logIn(formData);
        console.log('🔥 LOGIN RESPONSE:', JSON.stringify(data));  // <-- ADD THIS
        dispatch({ type: 'AUTH_SUCCESS', data: data })
    } catch (error) {
        console.log('🔥 LOGIN ERROR:', error);
        dispatch({ type: 'AUTH_FAIL' })
    }
}


export const signUp = (formData) => async (dispatch) => {

    dispatch({ type: 'AUTH_START' })
    try {
        const { data } = await AuthApi.signUp(formData);
        dispatch({ type: 'AUTH_SUCCESS', data: data })
    } catch (error) {
        console.log(error);
        dispatch({ type: 'AUTH_FAIL' })
    }
}


export const logOut = () => async (dispatch) => {
    dispatch({ type: "LOG_OUT" })
}